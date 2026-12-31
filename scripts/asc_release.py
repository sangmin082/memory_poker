#!/usr/bin/env python3
"""App Store Connect API로 기억 포커의 다음 버전 출시 준비를 한다.

--mode inspect  지금 상태만 보여 준다 (아무것도 바꾸지 않음)
--mode apply    아래를 만들거나 고친다. 여러 번 돌려도 결과는 같다.
  1. 인앱 결제 '광고 제거'(비소모성): 상품, 한국어·영어 표시 이름, 가격, 판매 국가,
     심사용 스크린샷, 심사 메모
  2. 앱 버전: 버전 만들기, 새로운 기능·설명(docs/APP_STORE.md), 빌드 연결, 앱 심사 메모
  3. 연령 등급 설문에 '광고' 항목이 있으면 '예'로
  4. 영어·일본어·중국어 번체 현지화가 없으면 추가: 이름·부제·설명·키워드·스크린샷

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
# 한국어 말고 지원하는 언어: 문서의 절 제목, 이름이 이미 쓰이고 있을 때 대신 쓸 이름
LOCALES = {
    "en-US": ("영어", ["Memory Poker: 16 Cards", "Memory Poker - Card Memory"]),
    "ja": ("일본어", ["記憶ポーカー：16枚のカード", "記憶ポーカー - トランプ記憶ゲーム"]),
    "zh-Hant": ("중국어 번체", ["記憶撲克：16 張牌", "記憶撲克 - 記憶力卡牌遊戲"]),
}


def doc_locale(locale):
    """App Store Connect의 언어 코드 → 문서에서 쓰는 언어 코드 (en-GB도 en-US 문구를 쓴다)"""
    if locale.startswith("ko"):
        return "ko"
    return next((code for code in LOCALES if locale.split("-")[0] == code.split("-")[0]
                 and (code != "zh-Hant" or locale == code)), None)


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
                # 심사 제출이 막힌 진짜 이유는 여기에 들어 있다
                for where, linked in ((err.get("meta") or {}).get("associatedErrors") or {}).items():
                    for sub in linked:
                        source = sub.get("source") or ""
                        parts.append(f"[{where}] {sub.get('code')}: {sub.get('detail') or sub.get('title')} {source}")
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

    def table_value(label, start):
        line = re.search(r"^\| " + re.escape(label) + r" \| (.+?) \|$", text[start:], re.M)
        return line.group(1).strip()

    texts = {"versions": {"ko": {
        "description": block("### 설명 (4000)"),
        "whatsNew": block("### 이 버전의 새로운 기능"),
    }}, "info": {}, "reviewNotes": block("### 앱 심사 정보 › 메모")}
    for code, (title, _) in LOCALES.items():
        start = text.index(f"\n## {title}\n")
        texts["versions"][code] = {
            "description": block("설명:", start=start),
            "whatsNew": block("새로운 기능:", start=start),
            "promotionalText": block("프로모션 텍스트:", start=start),
            "keywords": block("키워드:", start=start),
        }
        texts["info"][code] = {"name": table_value("이름", start), "subtitle": table_value("부제", start)}

    limits = {"description": 4000, "whatsNew": 4000, "promotionalText": 170, "keywords": 100, "name": 30, "subtitle": 30}
    fields = [(f"{code}.{k}", v, limits[k]) for part in ("versions", "info") for code, kv in texts[part].items()
              for k, v in kv.items()] + [("reviewNotes", texts["reviewNotes"], 4000)]
    for name, value, limit in fields:
        if len(value) > limit:
            raise SystemExit(f"{name}가 {limit}자를 넘습니다 ({len(value)}자)")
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
                  f"keywords={len(la.get('keywords') or '')}자 supportUrl={'있음' if la.get('supportUrl') else '없음'}")
            for shot_set in get_all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets"):
                count = len(get_all(f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots"))
                print(f"     스크린샷 {shot_set['attributes'].get('screenshotDisplayType')}: {count}장")
        inspect_game_center(app["id"], v["id"])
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
    # 새 순위표와 업적도 같은 심사에 넣는다
    listed = {(name, (rel or {}).get("data", {}).get("id")) for i in
              get_all(f"/v1/reviewSubmissions/{sub_id}/items?include=" + ",".join(k[3] for k in GAME_CENTER_KINDS.values()))
              for name, rel in (i.get("relationships") or {}).items() if (rel or {}).get("data")}
    for relation, kind, item_id in game_center_items(app_id):
        if (relation, item_id) not in listed:
            call("POST", "/v1/reviewSubmissionItems", body={"data": {
                "type": "reviewSubmissionItems",
                "relationships": {
                    "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                    relation: {"data": {"type": kind, "id": item_id}},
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
        lang = doc_locale(locale)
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

def upload_asset(create_path, create_type, relationship, parent_type, parent_id, file_path, checksum=True):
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
        "attributes": {"uploaded": True, **({"sourceFileChecksum": hashlib.md5(data).hexdigest()} if checksum else {})},
    }})


def editable_app_info(app_id):
    live = {"READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO", "PROCESSING_FOR_DISTRIBUTION"}
    infos = get_all(f"/v1/apps/{app_id}/appInfos")
    editable = [i for i in infos if (i["attributes"].get("state") or i["attributes"].get("appStoreState")) not in live]
    if not editable:
        raise ApiError("편집할 수 있는 앱 정보가 없습니다 (새 버전을 먼저 만들어야 함)")
    return editable[0]


def ensure_info(app_id, code, info_texts):
    info = editable_app_info(app_id)
    locs = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations")}
    korean = next((l for locale, l in locs.items() if locale.startswith("ko")), None)
    mine = next((l for locale, l in locs.items() if doc_locale(locale) == code), None)
    names = [info_texts["name"]] + LOCALES[code][1]

    if mine is None:
        privacy = (korean or {}).get("attributes", {}).get("privacyPolicyUrl")
        last_error = None
        for name in names:
            try:
                call("POST", "/v1/appInfoLocalizations", body={"data": {
                    "type": "appInfoLocalizations",
                    "attributes": {"locale": code, "name": name, "subtitle": info_texts["subtitle"],
                                   "privacyPolicyUrl": privacy},
                    "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}},
                }})
                return f"{code} 만듦: '{name}' / '{info_texts['subtitle']}'"
            except ApiError as e:
                last_error = e
                if "→ 409" not in str(e) or "subtitle" in str(e):
                    raise
        raise last_error

    # 버전 문구를 먼저 만들면 이름이 한국어로 복사되어 생기므로 고친다
    ea = mine["attributes"]
    done = []
    if ea.get("subtitle") != info_texts["subtitle"]:
        call("PATCH", f"/v1/appInfoLocalizations/{mine['id']}", body={"data": {
            "type": "appInfoLocalizations", "id": mine["id"], "attributes": {"subtitle": info_texts["subtitle"]},
        }})
        done.append(f"부제 '{info_texts['subtitle']}'")
    if ea.get("name") not in names:
        last_error = None
        for name in names:
            try:
                call("PATCH", f"/v1/appInfoLocalizations/{mine['id']}", body={"data": {
                    "type": "appInfoLocalizations", "id": mine["id"], "attributes": {"name": name},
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


def ensure_version_locale(version_id, code, texts):
    """버전에 이 언어가 없으면 문구를 만든다. 스크린샷은 store-screenshots 워크플로가 올린다."""
    locs = get_all(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations")
    korean = next((l for l in locs if l["attributes"]["locale"].startswith("ko")), None)
    ka = (korean or {}).get("attributes", {})
    urls = {k: ka[k] for k in ("supportUrl", "marketingUrl") if ka.get(k)}
    mine = next((l for l in locs if doc_locale(l["attributes"]["locale"]) == code), None)
    if mine:
        # 앱 이름을 먼저 만들면 URL이 빈 채로 저절로 생긴다. 지원 URL이 없으면 심사에 낼 수 없다.
        missing = {k: v for k, v in urls.items() if not mine["attributes"].get(k)}
        if not missing:
            return "있음"
        call("PATCH", f"/v1/appStoreVersionLocalizations/{mine['id']}", body={"data": {
            "type": "appStoreVersionLocalizations", "id": mine["id"], "attributes": missing,
        }})
        return "채움: " + "·".join(missing)
    call("POST", "/v1/appStoreVersionLocalizations", body={"data": {
        "type": "appStoreVersionLocalizations",
        "attributes": {"locale": code, **texts, **urls},
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
    }})
    return "만듦"


# MARK: - Game Center (scripts/game_center.json)

GAME_CENTER_KINDS = {
    # 종류: (v2 경로, 버전 경로와 관계 이름, 정의 파일의 키)
    "순위표": ("gameCenterLeaderboards", "gameCenterLeaderboardVersions", "gameCenterLeaderboardLocalizations",
             "gameCenterLeaderboardVersion", "leaderboards"),
    "업적": ("gameCenterAchievements", "gameCenterAchievementVersions", "gameCenterAchievementLocalizations",
           "gameCenterAchievementVersion", "achievements"),
}


def game_center_detail(app_id):
    return related(get_or_none(f"/v1/apps/{app_id}/gameCenterDetail"))


def ensure_game_center(app_id, version_id):
    """Game Center를 켜고 순위표·업적·이름·그림을 만든다. 이미 있는 것은 건드리지 않는다."""
    definition = json.load(open(os.path.join(ROOT, "scripts", "game_center.json"), encoding="utf-8"))
    detail = game_center_detail(app_id)
    if not detail:
        detail = call("POST", "/v1/gameCenterDetails", body={"data": {
            "type": "gameCenterDetails",
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
        }})["data"]
    made = []
    for title, (kind, versions, localizations, _, key) in GAME_CENTER_KINDS.items():
        existing = {x["attributes"]["vendorIdentifier"]: x
                    for x in get_all(f"/v1/gameCenterDetails/{detail['id']}/{kind}V2")}
        for spec in definition[key]:
            item = existing.get(spec["id"])
            if not item:
                attrs = {"referenceName": spec["ref"], "vendorIdentifier": spec["id"]}
                if key == "leaderboards":
                    attrs.update(defaultFormatter="INTEGER", submissionType="BEST_SCORE", scoreSortType="DESC")
                else:
                    attrs.update(points=spec["points"], showBeforeEarned=True, repeatable=False)
                item = call("POST", f"/v2/{kind}", body={
                    "data": {"type": kind, "attributes": attrs, "relationships": {
                        "gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": detail["id"]}},
                        "versions": {"data": [{"type": versions, "id": "${v1}"}]},
                    }},
                    "included": [{"type": versions, "id": "${v1}"}],
                })["data"]
                made.append(f"{title} {spec['ref']}")
            version = get_all(f"/v2/{kind}/{item['id']}/versions")[0]
            locs = {l["attributes"]["locale"]: l for l in get_all(f"/v2/{versions}/{version['id']}/localizations")}
            for locale, name in spec["name"].items():
                loc = locs.get(locale)
                if not loc:
                    attrs = {"locale": locale, "name": name}
                    if key == "leaderboards":
                        attrs.update(formatterSuffix=spec["suffix"][locale], formatterSuffixSingular=spec["suffixSingular"][locale])
                    else:
                        attrs.update(beforeEarnedDescription=spec["before"][locale], afterEarnedDescription=spec["after"][locale])
                    loc = call("POST", f"/v2/{localizations}", body={"data": {
                        "type": localizations, "attributes": attrs,
                        "relationships": {"version": {"data": {"type": versions, "id": version["id"]}}},
                    }})["data"]
                    made.append(f"{spec['ref']} {locale}")
                if key == "achievements" and not related(get_or_none(f"/v2/{localizations}/{loc['id']}/image")):
                    upload_asset("/v2/gameCenterAchievementImages", "gameCenterAchievementImages", "localization",
                                 localizations, loc["id"],
                                 os.path.join(ROOT, "scripts", "assets", "gamecenter", spec["image"]), checksum=False)

    # 이 앱 버전에서 Game Center를 켠다
    current = related(get_or_none(f"/v1/appStoreVersions/{version_id}/gameCenterAppVersion"))
    if not current:
        current = call("POST", "/v1/gameCenterAppVersions", body={"data": {
            "type": "gameCenterAppVersions",
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
        }})["data"]
    if not current["attributes"].get("enabled"):
        call("PATCH", f"/v1/gameCenterAppVersions/{current['id']}", body={"data": {
            "type": "gameCenterAppVersions", "id": current["id"], "attributes": {"enabled": True},
        }})
        made.append("버전에 연결")
    return f"{len(made)}가지 만듦" if made else "그대로"


def game_center_items(app_id):
    """아직 심사에 낸 적 없는 순위표·업적: (제출 항목의 관계 이름, 종류, id)"""
    detail = game_center_detail(app_id)
    if not detail:
        return []
    found = []
    for kind, versions, _, relation, _ in GAME_CENTER_KINDS.values():
        for item in get_all(f"/v1/gameCenterDetails/{detail['id']}/{kind}V2"):
            for version in get_all(f"/v2/{kind}/{item['id']}/versions"):
                if version["attributes"].get("state") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED"):
                    found.append((relation, versions, version["id"]))
    return found


def inspect_game_center(app_id, version_id):
    detail = game_center_detail(app_id)
    if not detail:
        print("  Game Center: 없음")
        return
    linked = related(get_or_none(f"/v1/appStoreVersions/{version_id}/gameCenterAppVersion"))
    print(f"  Game Center: 이 버전에서 {'켜짐' if linked and linked['attributes'].get('enabled') else '꺼짐'}")
    for title, (kind, versions, localizations, _, key) in GAME_CENTER_KINDS.items():
        for item in get_all(f"/v1/gameCenterDetails/{detail['id']}/{kind}V2"):
            version = get_all(f"/v2/{kind}/{item['id']}/versions")[0]
            locs = get_all(f"/v2/{versions}/{version['id']}/localizations")
            images = [related(get_or_none(f"/v2/{localizations}/{l['id']}/image")) for l in locs] if key == "achievements" else []
            states = {((i or {}).get("attributes", {}).get("assetDeliveryState") or {}).get("state", "없음") for i in images}
            print(f"   {title} {item['attributes']['referenceName']}: {version['attributes'].get('state')} "
                  f"언어 {len(locs)}개" + (f" 그림 {len(images)}장 {'·'.join(sorted(states))}" if images else ""))


def replace_screenshots(app_id, version_string, shots_dir):
    """언어마다 스크린샷을 shots_dir/<언어>의 png(이름순)로 모두 바꾼다."""
    version = next((v for v in versions_of(app_id) if v["attributes"]["versionString"] == version_string), None)
    if not version:
        raise ApiError(f"{version_string} 버전이 없습니다")
    state = version_state(version)
    if state not in EDITABLE_VERSION_STATES:
        raise ApiError(f"지금은 스크린샷을 바꿀 수 없는 상태입니다 ({state})")
    done = []
    for loc in get_all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations"):
        locale = loc["attributes"]["locale"]
        lang = doc_locale(locale)
        lang = "en" if lang == "en-US" else lang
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
        for code, (title, _) in LOCALES.items():
            step(f"{title} 앱 이름·부제", ensure_info, app_id, code, texts["info"][code])
            step(f"{title} 버전 문구", ensure_version_locale, version_id, code, texts["versions"][code])
        step("새로운 기능·설명", ensure_version_texts, version_id,
             texts["versions"])
        step("Game Center", ensure_game_center, app_id, version_id)
        step("빌드 연결", ensure_build, app_id, version_id, version_string)
        step("앱 심사 메모", ensure_review_detail, app_id, version_id, texts["reviewNotes"])
        step("연령 등급", ensure_age_rating_ads, app_id)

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
