#!/usr/bin/env python3
"""App Store Connect API로 기억 포커의 다음 버전 출시 준비를 한다.

--mode inspect  지금 상태만 보여 준다 (아무것도 바꾸지 않음)
--mode apply    아래를 만들거나 고친다. 여러 번 돌려도 결과는 같다.
  1. 인앱 결제 '광고 제거'(비소모성): 상품, 한국어·영어 표시 이름, 가격, 판매 국가,
     심사용 스크린샷, 심사 메모
  2. 앱 버전: 버전 만들기, 새로운 기능·설명(docs/APP_STORE.md), 빌드 연결, 앱 심사 메모
  3. 연령 등급 설문에 '광고' 항목이 있으면 '예'로
  4. 영어(en-US) 현지화가 없으면 추가: 이름·부제·설명·키워드·스크린샷

사람이 해야 하는 일은 하지 않는다: 앱 개인정보 보호(API가 없음), 유료 앱 계약, 심사 제출.
연락처 같은 개인정보는 로그에 찍지 않는다.

환경 변수: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH
"""

import argparse
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

IAP_PRODUCT_ID = "com.memorypoker.game.removeads"
IAP_REFERENCE_NAME = "광고 제거"
IAP_LOCALES = {
    "ko": ("광고 제거", "배너와 전면 광고를 없앱니다."),
    "en-US": ("Remove Ads", "Removes banner and full-screen ads."),
}
IAP_REVIEW_NOTE = (
    'Non-consumable. Tap "광고 제거" (Remove Ads) at the bottom right of the home screen to open '
    'the purchase sheet with the buy and "구매 복원" (Restore Purchase) buttons. The purchase removes '
    "the home-screen banner and the full-screen ads between rounds."
)
IAP_SCREENSHOT = os.path.join(ROOT, "scripts", "assets", "iap-review-remove-ads.png")
EN_SCREENSHOTS = os.path.join(ROOT, "scripts", "assets", "screenshots", "en")
EN_NAME_FALLBACKS = ["Memory Poker: 16 Cards", "Memory Poker - Card Memory"]

EDITABLE_VERSION_STATES = {
    "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY",
}


class ApiError(Exception):
    pass


# MARK: - API

def token():
    with open(os.environ["ASC_KEY_PATH"]) as f:
        key = f.read()
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
        key,
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def call(method, path, params=None, body=None):
    url = path if path.startswith("http") else API + path
    if params:
        url += ("&" if "?" in url else "?") + urllib.parse.urlencode(params)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token())
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as res:
            raw = res.read()
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        try:
            errors = json.loads(detail).get("errors", [])
            parts = []
            for err in errors:
                text = f"{err.get('code')}: {err.get('detail') or err.get('title')}"
                if err.get("source"):
                    text += f" {err['source']}"
                parts.append(text)
            detail = " | ".join(parts) or detail
        except ValueError:
            pass
        short = path.replace(API, "")
        raise ApiError(f"{method} {short} → {e.code}: {detail}") from None


def get_or_none(path, params=None):
    try:
        return call("GET", path, params)
    except ApiError as e:
        if "→ 404" in str(e):
            return None
        raise


def get_all(path, params=None):
    out = []
    res = call("GET", path, params)
    while True:
        out += res.get("data", [])
        nxt = (res.get("links") or {}).get("next")
        if not nxt:
            return out
        res = call("GET", nxt)


def related(res):
    """GET .../relationship 응답의 data (없으면 None)"""
    if not res:
        return None
    return res.get("data") or None


# MARK: - 문서에서 문구 읽기

def store_texts():
    text = open(os.path.join(ROOT, "docs", "APP_STORE.md"), encoding="utf-8").read()

    def block(marker, nth=0, start=0):
        at = text.index(marker, start)
        blocks = re.findall(r"```\n(.*?)\n```", text[at:], re.S)
        return blocks[nth].strip()

    english = text.index("## 영어")

    def table_value(label, start):
        line = re.search(r"^\| " + re.escape(label) + r" \| (.+?) \|$", text[start:], re.M)
        return line.group(1).strip()

    texts = {
        "ko": {
            "description": block("### 설명 (4000)"),
            "whatsNew": block("### 이 버전의 새로운 기능"),
        },
        "en": {
            "description": block("설명:", start=english),
            "whatsNew": block("### 이 버전의 새로운 기능", nth=1),
        },
        "reviewNotes": block("### 앱 심사 정보 › 메모"),
        "enInfo": {
            "name": table_value("이름", english),
            "subtitle": table_value("부제", english),
            "promotionalText": block("프로모션 텍스트:", start=english),
            "keywords": block("키워드:", start=english),
        },
    }
    for key, value in [("ko.description", texts["ko"]["description"]), ("en.description", texts["en"]["description"]),
                       ("reviewNotes", texts["reviewNotes"])]:
        if len(value) > 4000:
            raise SystemExit(f"{key}가 4000자를 넘습니다 ({len(value)}자)")
    return texts


# MARK: - 결과 기록

RESULTS = []


def step(name, func, *args):
    try:
        detail = func(*args)
        RESULTS.append(("✅", name, detail or ""))
        print(f"✅ {name}: {detail or ''}")
        return detail
    except ApiError as e:
        RESULTS.append(("❌", name, str(e)))
        print(f"❌ {name}: {e}")
        return None


def summary(lines):
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        with open(path, "a") as f:
            f.write("\n".join(lines) + "\n")


# MARK: - 조회

def find_app(bundle_id):
    apps = call("GET", "/v1/apps", {"filter[bundleId]": bundle_id})["data"]
    app = next((a for a in apps if a["attributes"]["bundleId"] == bundle_id), None)
    if not app:
        raise SystemExit(f"App Store Connect에 {bundle_id} 앱이 없습니다")
    return app


def versions_of(app_id):
    return get_all(f"/v1/apps/{app_id}/appStoreVersions", {"filter[platform]": "IOS", "limit": 50})


def version_state(version):
    attrs = version["attributes"]
    return attrs.get("appVersionState") or attrs.get("appStoreState")


def find_iap(app_id):
    for iap in get_all(f"/v1/apps/{app_id}/inAppPurchasesV2", {"limit": 200}):
        if iap["attributes"].get("productId") == IAP_PRODUCT_ID:
            return iap
    return None


def builds_for(app_id, version_string):
    res = call("GET", "/v1/builds", {
        "filter[app]": app_id,
        "filter[preReleaseVersion.version]": version_string,
        "sort": "-uploadedDate",
        "limit": 20,
    })
    return res.get("data", [])


def inspect(app, version_string):
    app_id = app["id"]
    print(f"\n== 앱: {app['attributes'].get('name')} ({app_id})")

    print("\n== 버전")
    for v in versions_of(app_id):
        a = v["attributes"]
        print(f"  {a['versionString']:8} {version_state(v):28} release={a.get('releaseType')} created={a.get('createdDate')}")

    print(f"\n== 빌드 ({version_string})")
    for b in builds_for(app_id, version_string)[:8]:
        a = b["attributes"]
        print(f"  build {a['version']:5} {a['processingState']:12} expired={a.get('expired')} uploaded={a.get('uploadedDate')}")

    print("\n== 인앱 결제")
    iap = find_iap(app_id)
    if not iap:
        print(f"  {IAP_PRODUCT_ID} 없음")
    else:
        a = iap["attributes"]
        print(f"  {a.get('productId')} type={a.get('inAppPurchaseType')} state={a.get('state')} "
              f"name={a.get('name')} familySharable={a.get('familySharable')} reviewNote={'있음' if a.get('reviewNote') else '없음'}")
        for loc in get_all(f"/v2/inAppPurchases/{iap['id']}/inAppPurchaseLocalizations"):
            la = loc["attributes"]
            print(f"  · {la.get('locale')}: {la.get('name')} / {la.get('description')} ({la.get('state')})")
        print(f"  가격: {describe_price(iap['id'])}")
        print(f"  판매 국가: {describe_availability(iap['id'])}")
        shot = related(get_or_none(f"/v2/inAppPurchases/{iap['id']}/appStoreReviewScreenshot"))
        print(f"  심사용 스크린샷: {describe_screenshot(shot)}")

    v = next((v for v in versions_of(app_id) if v["attributes"]["versionString"] == version_string), None)
    if v:
        print(f"\n== 버전 {version_string} 메타데이터")
        for loc in get_all(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
            la = loc["attributes"]
            print(f"  · {la.get('locale')}: whatsNew={short(la.get('whatsNew'))} description={len(la.get('description') or '')}자 "
                  f"keywords={len(la.get('keywords') or '')}자")
            for shot_set in get_all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets"):
                count = len(get_all(f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots"))
                print(f"     스크린샷 {shot_set['attributes'].get('screenshotDisplayType')}: {count}장")
        build = related(get_or_none(f"/v1/appStoreVersions/{v['id']}/build"))
        print(f"  연결된 빌드: {build['attributes']['version'] if build else '없음'}")
        detail = related(get_or_none(f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail"))
        if detail:
            da = detail["attributes"]
            contact = all(da.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail"))
            print(f"  심사 정보: 연락처 {'있음' if contact else '빠짐'}, 메모 {len(da.get('notes') or '')}자, "
                  f"데모 계정 필요={da.get('demoAccountRequired')}")
        else:
            print("  심사 정보: 없음")

    print("\n== 앱 정보 / 연령 등급")
    for info in get_all(f"/v1/apps/{app_id}/appInfos"):
        ia = info["attributes"]
        state = ia.get("state") or ia.get("appStoreState")
        print(f"  appInfo {info['id']} state={state}")
        locs = get_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations")
        print("   현지화: " + ", ".join(f"{l['attributes']['locale']}({l['attributes'].get('name')})" for l in locs))
        decl = related(get_or_none(f"/v1/appInfos/{info['id']}/ageRatingDeclaration"))
        if decl:
            print("   연령 등급: " + json.dumps(decl["attributes"], ensure_ascii=False))


def short(text, n=40):
    if not text:
        return "없음"
    text = text.replace("\n", " ")
    return text[:n] + ("…" if len(text) > n else "")


def describe_price(iap_id):
    sched = related(get_or_none(f"/v2/inAppPurchases/{iap_id}/iapPriceSchedule"))
    if not sched:
        return "없음"
    res = get_or_none(f"/v1/inAppPurchasePriceSchedules/{sched['id']}/manualPrices",
                      {"include": "inAppPurchasePricePoint,territory", "limit": 50})
    if not res or not res.get("data"):
        return "없음"
    points = {i["id"]: i for i in res.get("included", []) if i["type"] == "inAppPurchasePricePoints"}
    out = []
    for price in res["data"]:
        pp_id = (((price.get("relationships") or {}).get("inAppPurchasePricePoint") or {}).get("data") or {}).get("id")
        terr = (((price.get("relationships") or {}).get("territory") or {}).get("data") or {}).get("id")
        pp = points.get(pp_id)
        out.append(f"{terr} {pp['attributes'].get('customerPrice') if pp else '?'}")
    return ", ".join(out)


def describe_availability(iap_id):
    avail = related(get_or_none(f"/v2/inAppPurchases/{iap_id}/inAppPurchaseAvailability"))
    if not avail:
        return "없음"
    terr = get_all(f"/v1/inAppPurchaseAvailabilities/{avail['id']}/availableTerritories", {"limit": 200})
    return f"{len(terr)}개 국가, 새 국가 자동 추가={avail['attributes'].get('availableInNewTerritories')}"


def describe_screenshot(shot):
    if not shot:
        return "없음"
    state = (shot["attributes"].get("assetDeliveryState") or {}).get("state")
    return f"{shot['attributes'].get('fileName')} ({state})"


# MARK: - 인앱 결제

def ensure_iap(app_id):
    iap = find_iap(app_id)
    if iap:
        attrs = {}
        if iap["attributes"].get("reviewNote") != IAP_REVIEW_NOTE:
            attrs["reviewNote"] = IAP_REVIEW_NOTE
        if attrs:
            call("PATCH", f"/v2/inAppPurchases/{iap['id']}",
                 body={"data": {"type": "inAppPurchases", "id": iap["id"], "attributes": attrs}})
            return iap["id"], "있음 (심사 메모 갱신)"
        return iap["id"], "있음"
    res = call("POST", "/v2/inAppPurchases", body={"data": {
        "type": "inAppPurchases",
        "attributes": {
            "name": IAP_REFERENCE_NAME,
            "productId": IAP_PRODUCT_ID,
            "inAppPurchaseType": "NON_CONSUMABLE",
            "reviewNote": IAP_REVIEW_NOTE,
            # 가족 공유는 한 번 켜면 끌 수 없어서 끈 채로 둔다
            "familySharable": False,
        },
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
    }})
    return res["data"]["id"], "새로 만듦"


def ensure_iap_localizations(iap_id):
    existing = {l["attributes"]["locale"]: l for l in get_all(f"/v2/inAppPurchases/{iap_id}/inAppPurchaseLocalizations")}
    done = []
    for locale, (name, description) in IAP_LOCALES.items():
        loc = existing.get(locale)
        if loc:
            la = loc["attributes"]
            if la.get("name") != name or la.get("description") != description:
                call("PATCH", f"/v1/inAppPurchaseLocalizations/{loc['id']}", body={"data": {
                    "type": "inAppPurchaseLocalizations", "id": loc["id"],
                    "attributes": {"name": name, "description": description},
                }})
                done.append(f"{locale} 고침")
            else:
                done.append(f"{locale} 있음")
        else:
            call("POST", "/v1/inAppPurchaseLocalizations", body={"data": {
                "type": "inAppPurchaseLocalizations",
                "attributes": {"locale": locale, "name": name, "description": description},
                "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap_id}}},
            }})
            done.append(f"{locale} 만듦")
    return ", ".join(done)


def ensure_iap_price(iap_id, krw):
    current = describe_price(iap_id)
    if current != "없음":
        return f"이미 있음 ({current}) — 바꾸려면 App Store Connect에서"
    points = get_all(f"/v2/inAppPurchases/{iap_id}/pricePoints", {"filter[territory]": "KOR", "limit": 200})
    point = next((p for p in points if float(p["attributes"]["customerPrice"]) == float(krw)), None)
    if not point:
        near = sorted(points, key=lambda p: abs(float(p["attributes"]["customerPrice"]) - krw))[:5]
        raise ApiError(f"₩{krw} 가격대가 없습니다. 가까운 값: "
                       + ", ".join(p["attributes"]["customerPrice"] for p in near))
    call("POST", "/v1/inAppPurchasePriceSchedules", body={
        "data": {
            "type": "inAppPurchasePriceSchedules",
            "relationships": {
                "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap_id}},
                "baseTerritory": {"data": {"type": "territories", "id": "KOR"}},
                "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${price}"}]},
            },
        },
        "included": [{
            "type": "inAppPurchasePrices",
            "id": "${price}",
            "attributes": {"startDate": None},
            "relationships": {
                "inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": point["id"]}},
            },
        }],
    })
    return f"₩{krw} (대한민국 기준, 다른 나라는 자동 환산)"


def ensure_iap_availability(iap_id):
    current = describe_availability(iap_id)
    if current != "없음" and not current.startswith("0개"):
        return f"이미 있음 ({current})"
    territories = get_all("/v1/territories", {"limit": 200})
    call("POST", "/v1/inAppPurchaseAvailabilities", body={"data": {
        "type": "inAppPurchaseAvailabilities",
        "attributes": {"availableInNewTerritories": True},
        "relationships": {
            "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap_id}},
            "availableTerritories": {"data": [{"type": "territories", "id": t["id"]} for t in territories]},
        },
    }})
    return f"전체 {len(territories)}개 국가"


def ensure_iap_screenshot(iap_id):
    shot = related(get_or_none(f"/v2/inAppPurchases/{iap_id}/appStoreReviewScreenshot"))
    if shot:
        state = (shot["attributes"].get("assetDeliveryState") or {}).get("state")
        if state in ("COMPLETE", "UPLOAD_COMPLETE"):
            return f"이미 있음 ({describe_screenshot(shot)})"
        call("DELETE", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{shot['id']}")

    data = open(IAP_SCREENSHOT, "rb").read()
    res = call("POST", "/v1/inAppPurchaseAppStoreReviewScreenshots", body={"data": {
        "type": "inAppPurchaseAppStoreReviewScreenshots",
        "attributes": {"fileName": os.path.basename(IAP_SCREENSHOT), "fileSize": len(data)},
        "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap_id}}},
    }})
    created = res["data"]
    for op in created["attributes"].get("uploadOperations") or []:
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=chunk, method=op["method"])
        for header in op.get("requestHeaders") or []:
            req.add_header(header["name"], header["value"])
        try:
            urllib.request.urlopen(req, timeout=120).read()
        except urllib.error.HTTPError as e:
            raise ApiError(f"스크린샷 업로드 실패 ({e.code})") from None
    call("PATCH", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{created['id']}", body={"data": {
        "type": "inAppPurchaseAppStoreReviewScreenshots", "id": created["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()},
    }})
    return f"올림 ({len(data) // 1024}KB)"


def iap_state(iap_id):
    res = call("GET", f"/v2/inAppPurchases/{iap_id}")
    return res["data"]["attributes"].get("state")


def submit_iap(app_id):
    iap = find_iap(app_id)
    if not iap:
        raise ApiError("인앱 결제 상품이 없습니다")
    state = iap["attributes"].get("state")
    if state != "READY_TO_SUBMIT":
        return f"제출할 상태가 아님 ({state})"
    call("POST", "/v1/inAppPurchaseSubmissions", body={"data": {
        "type": "inAppPurchaseSubmissions",
        "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap["id"]}}},
    }})
    return "제출함"


def submit_version(app_id, version_string):
    """버전을 심사에 제출한다. 붙은 빌드가 가장 최신의 처리 완료 빌드일 때만."""
    version = next((v for v in versions_of(app_id) if v["attributes"]["versionString"] == version_string), None)
    if not version:
        raise ApiError(f"{version_string} 버전이 없습니다")
    state = version_state(version)
    if state != "PREPARE_FOR_SUBMISSION":
        return f"제출할 상태가 아님 ({state})"
    current = related(get_or_none(f"/v1/appStoreVersions/{version['id']}/build"))
    if not current:
        raise ApiError("연결된 빌드가 없습니다")
    builds = [b for b in builds_for(app_id, version_string)
              if b["attributes"]["processingState"] == "VALID" and not b["attributes"].get("expired")]
    newest = max(builds, key=lambda b: int(b["attributes"]["version"]) if b["attributes"]["version"].isdigit() else 0)
    if current["id"] != newest["id"]:
        raise ApiError(f"연결된 빌드가 최신({newest['attributes']['version']})이 아닙니다. apply를 먼저 돌리세요")

    # 열려 있는 제출 묶음이 있으면 다시 쓰고, 없으면 만든다
    open_subs = call("GET", "/v1/reviewSubmissions", {
        "filter[app]": app_id, "filter[platform]": "IOS", "filter[state]": "READY_FOR_REVIEW",
    }).get("data", [])
    if open_subs:
        sub_id = open_subs[0]["id"]
    else:
        sub_id = call("POST", "/v1/reviewSubmissions", body={"data": {
            "type": "reviewSubmissions",
            "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
        }})["data"]["id"]
    items = call("GET", f"/v1/reviewSubmissions/{sub_id}/items", {"include": "appStoreVersion"}).get("data", [])
    has_version = any(((i.get("relationships") or {}).get("appStoreVersion") or {}).get("data", {}) and
                      i["relationships"]["appStoreVersion"]["data"]["id"] == version["id"] for i in items)
    if not has_version:
        call("POST", "/v1/reviewSubmissionItems", body={"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}},
            },
        }})
    res = call("PATCH", f"/v1/reviewSubmissions/{sub_id}", body={"data": {
        "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True},
    }})
    return f"{version_string} (빌드 {newest['attributes']['version']}) 제출함 → {res['data']['attributes'].get('state')}"


# MARK: - 앱 버전

def ensure_version(app_id, version_string):
    versions = versions_of(app_id)
    version = next((v for v in versions if v["attributes"]["versionString"] == version_string), None)
    if version:
        return version["id"], f"있음 ({version_state(version)})"
    editable = [v for v in versions if version_state(v) in EDITABLE_VERSION_STATES]
    if editable:
        other = editable[0]["attributes"]["versionString"]
        raise ApiError(f"편집 중인 다른 버전({other})이 있어 {version_string}을 만들지 않았습니다")
    res = call("POST", "/v1/appStoreVersions", body={"data": {
        "type": "appStoreVersions",
        "attributes": {"platform": "IOS", "versionString": version_string, "releaseType": "AFTER_APPROVAL"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
    }})
    return res["data"]["id"], "새로 만듦 (심사 통과 후 자동 출시)"


def ensure_version_texts(version_id, texts):
    done = []
    for loc in get_all(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations"):
        locale = loc["attributes"]["locale"]
        lang = "ko" if locale.startswith("ko") else "en" if locale.startswith("en") else None
        if not lang:
            done.append(f"{locale} 건너뜀")
            continue
        want = texts[lang]
        la = loc["attributes"]
        attrs = {k: v for k, v in want.items() if (la.get(k) or "").strip() != v}
        if attrs:
            call("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}", body={"data": {
                "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": attrs,
            }})
            done.append(f"{locale}: " + "·".join(attrs))
        else:
            done.append(f"{locale} 그대로")
    return ", ".join(done) or "현지화 없음"


def ensure_build(app_id, version_id, version_string):
    builds = [b for b in builds_for(app_id, version_string)
              if b["attributes"]["processingState"] == "VALID" and not b["attributes"].get("expired")]
    if not builds:
        raise ApiError(f"{version_string}의 처리 완료된 빌드가 없습니다 (TestFlight 처리 중일 수 있음)")
    newest = max(builds, key=lambda b: int(b["attributes"]["version"]) if b["attributes"]["version"].isdigit() else 0)
    current = related(get_or_none(f"/v1/appStoreVersions/{version_id}/build"))
    if current and current["id"] == newest["id"]:
        return f"빌드 {newest['attributes']['version']} 이미 연결됨"
    call("PATCH", f"/v1/appStoreVersions/{version_id}/relationships/build",
         body={"data": {"type": "builds", "id": newest["id"]}})
    return f"빌드 {newest['attributes']['version']} 연결"


def ensure_review_detail(app_id, version_id, notes):
    detail = related(get_or_none(f"/v1/appStoreVersions/{version_id}/appStoreReviewDetail"))
    if detail:
        da = detail["attributes"]
        attrs = {}
        if (da.get("notes") or "").strip() != notes:
            attrs["notes"] = notes
        if da.get("demoAccountRequired") is not False:
            attrs["demoAccountRequired"] = False
        if attrs:
            call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", body={"data": {
                "type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs,
            }})
            return "메모 갱신"
        return "그대로"

    # 새 버전에 심사 정보가 없으면 이전 버전의 연락처를 그대로 가져온다
    contact = None
    for v in sorted(versions_of(app_id), key=lambda v: v["attributes"].get("createdDate") or "", reverse=True):
        if v["id"] == version_id:
            continue
        prev = related(get_or_none(f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail"))
        if prev and prev["attributes"].get("contactEmail"):
            contact = {k: prev["attributes"].get(k) for k in
                       ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")}
            break
    if not contact:
        raise ApiError("이전 버전에 심사 연락처가 없어 새로 만들 수 없습니다")
    call("POST", "/v1/appStoreReviewDetails", body={"data": {
        "type": "appStoreReviewDetails",
        "attributes": {**contact, "demoAccountRequired": False, "notes": notes},
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
    }})
    return "만듦 (연락처는 이전 버전에서 복사)"


def ensure_age_rating_ads(app_id):
    decl = related(get_or_none(f"/v1/appInfos/{editable_app_info(app_id)['id']}/ageRatingDeclaration"))
    if not decl:
        raise ApiError("연령 등급 설문을 찾지 못했습니다")
    attrs = decl["attributes"]
    if "advertising" not in attrs:
        return "설문에 광고 항목이 없어 그대로 둠"
    if attrs.get("advertising") is True:
        return "광고: 이미 예"
    call("PATCH", f"/v1/ageRatingDeclarations/{decl['id']}", body={"data": {
        "type": "ageRatingDeclarations", "id": decl["id"], "attributes": {"advertising": True},
    }})
    return "광고: 예로 바꿈"


# MARK: - 영어 현지화

def upload_asset(create_path, create_type, relationship, parent_type, parent_id, file_path):
    data = open(file_path, "rb").read()
    res = call("POST", create_path, body={"data": {
        "type": create_type,
        "attributes": {"fileName": os.path.basename(file_path), "fileSize": len(data)},
        "relationships": {relationship: {"data": {"type": parent_type, "id": parent_id}}},
    }})
    created = res["data"]
    for op in created["attributes"].get("uploadOperations") or []:
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=chunk, method=op["method"])
        for header in op.get("requestHeaders") or []:
            req.add_header(header["name"], header["value"])
        try:
            urllib.request.urlopen(req, timeout=120).read()
        except urllib.error.HTTPError as e:
            raise ApiError(f"{os.path.basename(file_path)} 업로드 실패 ({e.code})") from None
    call("PATCH", f"{create_path}/{created['id']}", body={"data": {
        "type": create_type, "id": created["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()},
    }})


def editable_app_info(app_id):
    live = {"READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO", "PROCESSING_FOR_DISTRIBUTION"}
    infos = get_all(f"/v1/apps/{app_id}/appInfos")
    editable = [i for i in infos if (i["attributes"].get("state") or i["attributes"].get("appStoreState")) not in live]
    if not editable:
        raise ApiError("편집할 수 있는 앱 정보가 없습니다 (새 버전을 먼저 만들어야 함)")
    return editable[0]


def ensure_english_info(app_id, info_texts):
    info = editable_app_info(app_id)
    locs = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations")}
    korean = next((l for locale, l in locs.items() if locale.startswith("ko")), None)
    english = next((l for locale, l in locs.items() if locale.startswith("en")), None)
    names = [info_texts["name"]] + EN_NAME_FALLBACKS

    if english is None:
        privacy = (korean or {}).get("attributes", {}).get("privacyPolicyUrl")
        last_error = None
        for name in names:
            try:
                call("POST", "/v1/appInfoLocalizations", body={"data": {
                    "type": "appInfoLocalizations",
                    "attributes": {"locale": "en-US", "name": name, "subtitle": info_texts["subtitle"],
                                   "privacyPolicyUrl": privacy},
                    "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}},
                }})
                return f"en-US 만듦: '{name}' / '{info_texts['subtitle']}'"
            except ApiError as e:
                last_error = e
                if "→ 409" not in str(e) or "subtitle" in str(e):
                    raise
        raise last_error

    # 영어 버전 문구를 만들면 이름이 한국어로 복사되어 생기므로 영어로 고친다
    ea = english["attributes"]
    done = []
    if ea.get("subtitle") != info_texts["subtitle"]:
        call("PATCH", f"/v1/appInfoLocalizations/{english['id']}", body={"data": {
            "type": "appInfoLocalizations", "id": english["id"], "attributes": {"subtitle": info_texts["subtitle"]},
        }})
        done.append(f"부제 '{info_texts['subtitle']}'")
    if ea.get("name") not in names:
        last_error = None
        for name in names:
            try:
                call("PATCH", f"/v1/appInfoLocalizations/{english['id']}", body={"data": {
                    "type": "appInfoLocalizations", "id": english["id"], "attributes": {"name": name},
                }})
                done.append(f"이름 '{name}'")
                last_error = None
                break
            except ApiError as e:
                last_error = e
                if "→ 409" not in str(e):
                    raise
        if last_error:
            raise last_error
    return ", ".join(done) or f"그대로 ('{ea.get('name')}' / '{ea.get('subtitle')}')"


def ensure_english_version(version_id, texts):
    locs = get_all(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations")
    english = next((l for l in locs if l["attributes"]["locale"].startswith("en")), None)
    korean = next((l for l in locs if l["attributes"]["locale"].startswith("ko")), None)
    done = []
    if not english:
        ka = (korean or {}).get("attributes", {})
        res = call("POST", "/v1/appStoreVersionLocalizations", body={"data": {
            "type": "appStoreVersionLocalizations",
            "attributes": {
                "locale": "en-US",
                "description": texts["en"]["description"],
                "whatsNew": texts["en"]["whatsNew"],
                "keywords": texts["enInfo"]["keywords"],
                "promotionalText": texts["enInfo"]["promotionalText"],
                "supportUrl": ka.get("supportUrl"),
                "marketingUrl": ka.get("marketingUrl"),
            },
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
        }})
        english = res["data"]
        done.append("문구 만듦")
    else:
        done.append("문구 있음")

    # 스크린샷: 한국어와 같은 화면 크기 칸에 영어 스크린샷을 올린다
    sets = get_all(f"/v1/appStoreVersionLocalizations/{english['id']}/appScreenshotSets")
    filled = [s for s in sets if get_all(f"/v1/appScreenshotSets/{s['id']}/appScreenshots")]
    if filled:
        done.append("스크린샷 있음")
        return ", ".join(done)
    display_type = "APP_IPHONE_67"
    if korean:
        for s in get_all(f"/v1/appStoreVersionLocalizations/{korean['id']}/appScreenshotSets"):
            display_type = s["attributes"]["screenshotDisplayType"]
            break
    target = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == display_type), None)
    if not target:
        target = call("POST", "/v1/appScreenshotSets", body={"data": {
            "type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": display_type},
            "relationships": {"appStoreVersionLocalization": {
                "data": {"type": "appStoreVersionLocalizations", "id": english["id"]}}},
        }})["data"]
    files = sorted(f for f in os.listdir(EN_SCREENSHOTS) if f.endswith(".png"))
    for name in files:
        upload_asset("/v1/appScreenshots", "appScreenshots", "appScreenshotSet", "appScreenshotSets",
                     target["id"], os.path.join(EN_SCREENSHOTS, name))
    done.append(f"스크린샷 {len(files)}장 ({display_type})")
    return ", ".join(done)


def replace_screenshots(app_id, version_string, shots_dir):
    """한국어·영어 스크린샷을 shots_dir/ko, shots_dir/en 의 png(이름순)로 모두 바꾼다."""
    version = next((v for v in versions_of(app_id) if v["attributes"]["versionString"] == version_string), None)
    if not version:
        raise ApiError(f"{version_string} 버전이 없습니다")
    state = version_state(version)
    if state not in EDITABLE_VERSION_STATES:
        raise ApiError(f"지금은 스크린샷을 바꿀 수 없는 상태입니다 ({state})")
    done = []
    for loc in get_all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations"):
        locale = loc["attributes"]["locale"]
        lang = "ko" if locale.startswith("ko") else "en" if locale.startswith("en") else None
        folder = os.path.join(shots_dir, lang) if lang else None
        if not folder or not os.path.isdir(folder):
            done.append(f"{locale} 건너뜀")
            continue
        files = sorted(f for f in os.listdir(folder) if f.endswith(".png"))
        if not files:
            done.append(f"{locale} 파일 없음")
            continue
        sets = get_all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")
        display_type = sets[0]["attributes"]["screenshotDisplayType"] if sets else "APP_IPHONE_67"
        target = next((x for x in sets if x["attributes"]["screenshotDisplayType"] == display_type), None)
        if not target:
            target = call("POST", "/v1/appScreenshotSets", body={"data": {
                "type": "appScreenshotSets",
                "attributes": {"screenshotDisplayType": display_type},
                "relationships": {"appStoreVersionLocalization": {
                    "data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}},
            }})["data"]
        old = get_all(f"/v1/appScreenshotSets/{target['id']}/appScreenshots")
        for shot in old:
            call("DELETE", f"/v1/appScreenshots/{shot['id']}")
        for name in files:
            upload_asset("/v1/appScreenshots", "appScreenshots", "appScreenshotSet", "appScreenshotSets",
                         target["id"], os.path.join(folder, name))
        done.append(f"{locale}: {len(old)}장 → {len(files)}장 ({display_type})")
    return ", ".join(done)


# MARK: - 실행

def apply(app, version_string, krw):
    app_id = app["id"]
    texts = store_texts()

    iap = step("인앱 결제 상품", ensure_iap, app_id)
    if iap:
        iap_id = iap[0]
        step("인앱 결제 표시 이름", ensure_iap_localizations, iap_id)
        step("인앱 결제 가격", ensure_iap_price, iap_id, krw)
        step("인앱 결제 판매 국가", ensure_iap_availability, iap_id)
        step("인앱 결제 심사용 스크린샷", ensure_iap_screenshot, iap_id)
        step("인앱 결제 상태", iap_state, iap_id)

    version = step(f"버전 {version_string}", ensure_version, app_id, version_string)
    if version:
        version_id = version[0]
        step("새로운 기능·설명", ensure_version_texts, version_id,
             {"ko": texts["ko"], "en": texts["en"]})
        step("빌드 연결", ensure_build, app_id, version_id, version_string)
        step("앱 심사 메모", ensure_review_detail, app_id, version_id, texts["reviewNotes"])
        step("연령 등급", ensure_age_rating_ads, app_id)
        step("영어 앱 이름·부제", ensure_english_info, app_id, texts["enInfo"])
        step("영어 설명·스크린샷", ensure_english_version, version_id, texts)

    lines = [f"## App Store Connect: {app['attributes'].get('name')} {version_string}", "",
             "| | 단계 | 결과 |", "|---|---|---|"]
    for mark, name, detail in RESULTS:
        flat = str(detail).replace("|", "/").replace("\n", " ")
        lines.append(f"| {mark} | {name} | {flat} |")
    lines += ["", "사람이 해야 하는 일: 앱 개인정보 보호 수정, 버전에 인앱 결제 추가, 심사 제출."]
    summary(lines)
    return all(mark == "✅" for mark, _, _ in RESULTS)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--mode", choices=["inspect", "apply", "submit-iap", "submit", "screenshots"], default="inspect")
    parser.add_argument("--iap-price-krw", type=int, default=3300)
    parser.add_argument("--shots-dir", default="screenshots")
    args = parser.parse_args()

    app = find_app(args.bundle_id)
    if args.mode == "submit-iap":
        # 앱 버전을 제출할 때 인앱 결제를 함께 고르지 못했을 때 쓴다
        ok = step("인앱 결제 심사 제출", submit_iap, app["id"]) is not None
        iap = find_iap(app["id"])
        if iap:
            step("인앱 결제 상태", iap_state, iap["id"])
        if not ok:
            sys.exit(1)
        return
    if args.mode == "screenshots":
        ok = step("스크린샷 바꾸기", replace_screenshots, app["id"], args.version, args.shots_dir) is not None
        if not ok:
            sys.exit(1)
        return
    if args.mode == "submit":
        ok = step("앱 버전 심사 제출", submit_version, app["id"], args.version) is not None
        print("\n== 제출 후 상태")
        inspect(app, args.version)
        if not ok:
            sys.exit(1)
        return
    if args.mode == "inspect":
        inspect(app, args.version)
        return
    ok = apply(app, args.version, args.iap_price_krw)
    print("\n== 적용 후 상태")
    inspect(app, args.version)
    if not ok:
        sys.exit(1)


if __name__ == "__main__":
    main()
