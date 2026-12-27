#!/usr/bin/env python3
"""scripts/i18n/*.tsv(한국어 키 ⇥ 영어 ⇥ 일본어 ⇥ 중국어 번체)를 Localizable.xcstrings에 넣는다.
키의 줄바꿈은 \\n으로 적는다. 영어 칸이 비어 있으면 지금 영어를 그대로 둔다.
빠진 번역이나 서식 지정자가 다른 번역이 있으면 실패한다."""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "MemoryPoker", "Localizable.xcstrings")
LANGS = ["en", "ja", "zh-Hant"]


def specs(text):
    """서식 지정자를 인수 순서대로 (%1$@와 %@를 같은 것으로 본다)"""
    out, auto = {}, 0
    for pos, kind in re.findall(r"%(?:(\d+)\$)?(lld|@)", text):
        if not pos:
            auto += 1
        out[int(pos) if pos else auto] = kind
    return out


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


catalog = json.load(open(CATALOG, encoding="utf-8"))
strings = catalog["strings"]
for path in sorted(glob.glob(os.path.join(ROOT, "scripts", "i18n", "*.tsv"))):
    for number, line in enumerate(open(path, encoding="utf-8"), 1):
        line = line.rstrip("\n")
        if not line:
            continue
        cells = [c.replace("\\n", "\n") for c in line.split("\t")]
        if len(cells) != 4:
            sys.exit(f"{path}:{number}: 칸이 {len(cells)}개입니다: {line}")
        locs = strings.setdefault(cells[0], {}).setdefault("localizations", {})
        locs.setdefault("ko", unit(cells[0]))
        for lang, value in zip(LANGS, cells[1:]):
            if value:
                locs[lang] = unit(value)

bad = []
for key, entry in strings.items():
    want = specs(key)
    for lang in ["ko"] + LANGS:
        value = entry.get("localizations", {}).get(lang, {}).get("stringUnit", {}).get("value")
        if value is None:
            bad.append(f"{lang} 없음: {key!r}")
        elif specs(value) != want:
            bad.append(f"{lang} 서식이 다름: {key!r} → {value!r}")
if bad:
    sys.exit("\n".join(bad))

catalog["strings"] = dict(sorted(strings.items()))
with open(CATALOG, "w", encoding="utf-8") as f:
    json.dump(catalog, f, ensure_ascii=False, indent=2, separators=(",", " : "))
    f.write("\n")
print(f"{len(strings)}개 문구, {len(LANGS) + 1}개 언어")
