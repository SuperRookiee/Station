"""코레일 전동열차 시각표(xlsx)에서 급행 정차역을 뽑아 Config/express.json의 코레일 노선 항목을 바꾼다.
9호선·공항철도처럼 코레일 시각표에 없는 노선의 항목은 그대로 둔다. 시각표가 바뀌면 다시 돌린다.

시각표는 korail.com → 승차권 → 열차운임/시간표의 "광역전철" 게시물에서 받는다.

  python3 -I Config/gen_express_korail.py Config/lines.json Config/express.json "2026.9.1." \
      1호선-평일=<xlsx> 1호선-휴일=<xlsx> 경의중앙-평일=<xlsx> 경의중앙-휴일=<xlsx> 수인분당=<xlsx> 안산과천=<xlsx>
  python3 Config/gen_express.py Config/express.json Config/lines.json Station/Models/ExpressData.swift

시각표 읽는 법: 역 이름이 있는 줄이 도착 시각, 바로 아랫줄이 출발(통과) 시각이다.
도착 시각이 있으면(또는 시발역이면) 정차, 출발 시각만 있으면 통과로 본다.
지나는 역이 하나라도 있는 열차만 급행으로 친다. 열차 번호는 K를 떼고 4자리로 맞춘다(실시간 자료의 형식).
"""
import collections, json, re, sys, zipfile
import xml.etree.ElementTree as ET

NS = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
      "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships"}

def load(path):
    """시트 이름 → {줄: {열: 값}}. 외부 라이브러리 없이 필요한 만큼만 읽는다."""
    z = zipfile.ZipFile(path)
    shared = []
    if "xl/sharedStrings.xml" in z.namelist():
        for si in ET.fromstring(z.read("xl/sharedStrings.xml")).findall("m:si", NS):
            shared.append("".join(t.text or "" for t in si.iter("{%s}t" % NS["m"])))
    rels = {r.get("Id"): r.get("Target") for r in ET.fromstring(z.read("xl/_rels/workbook.xml.rels"))}
    sheets = {}
    for s in ET.fromstring(z.read("xl/workbook.xml")).find("m:sheets", NS):
        target = rels[s.get("{%s}id" % NS["r"])]
        target = target.lstrip("/") if target.startswith("/") else "xl/" + target
        rows = {}
        for c in ET.fromstring(z.read(target)).iter("{%s}c" % NS["m"]):
            ref, v, t = c.get("r"), c.find("m:v", NS), c.get("t")
            if t == "inlineStr": value = "".join(x.text or "" for x in c.iter("{%s}t" % NS["m"]))
            elif v is None: continue
            elif t == "s": value = shared[int(v.text)]
            else: value = v.text
            col = 0
            for ch in re.match(r"[A-Z]+", ref).group(0): col = col * 26 + ord(ch) - 64
            rows.setdefault(int(re.search(r"[0-9]+", ref).group(0)) - 1, {})[col - 1] = value
        sheets[s.get("name")] = rows
    return sheets

# 시각표의 줄임 역 이름 → 앱의 역 이름
ALIAS = {"1지청": "청량리", "지하청": "청량리", "지하서": "서울역", "1지서": "서울역", "서울": "서울역", "평지제": "평택지제",
         "1양정": "양정", "1양원": "양원", "신인천": "인천", "당고개": "불암산", "항공대": "한국항공대", "쌍용나": "쌍용",
         "1종로": "종로3가", "1동대": "동대문", "동두중": "동두천중앙", "디엠시": "디지털미디어시티", "신수원": "수원",
         "구룡역": "구룡", "로데오": "압구정로데오", "평촌동": "평촌", "과천청": "정부과천청사", "4이촌": "이촌",
         "4서울": "서울역", "4충무": "충무로", "4동운": "동대문역사문화공원", "4동대": "동대문", "미아4": "미아사거리", "4창동": "창동", "별가람": "별내별가람"}
# 여객을 취급하지 않아 앱의 역 목록에 없는 곳 (신호장·연결선)
IGNORED = {"마전", "시흥연"}

def line_of(kind, sheet):
    if kind == "1호선": return "1호선"
    if kind == "안산과천": return "4호선"
    if kind == "수인분당": return "수인분당선"
    if "경춘" in sheet or "망우" in sheet: return "경춘선"
    return "경의중앙선" if "경의" in sheet else None

def family(line, sheet, number):
    """열차 번호대로 급행 계통을 나눈다. 번호대가 바뀌면 여기를 고친다."""
    n = int(number)
    if line == "1호선":
        if "서울급행" in sheet: return "경부선 서울역 급행"
        if "경인급행" in sheet: return "경인선 급행"
        if "경인" in sheet and 1600 <= n < 1700: return "경원선 급행"
        if "경부" in sheet and 1900 <= n < 2000: return "경부선 급행"
    if line == "경의중앙선":
        if 5700 <= n < 5800: return "경의선 급행"
        if 5850 <= n < 5900: return "중앙선 급행"
        if 2500 <= n < 2600: return "경의선 서울역 급행"
    if line == "경춘선" and 8400 <= n < 8500: return "경춘선 급행"
    if line == "4호선" and 4400 <= n < 4500: return "4호선 급행"
    if line == "수인분당선":
        if 6350 <= n < 6400: return "수인선 급행"
        if 6300 <= n < 6350: return "분당선 급행"
    return None

def number_of(value):
    try: return float(value)
    except (TypeError, ValueError): return None

def main():
    lines_path, express_path, asof = sys.argv[1:4]
    inputs = [a.split("=", 1) for a in sys.argv[4:]]
    order = {}
    for l in json.load(open(lines_path, encoding="utf-8")):
        names = order.setdefault(l["apiName"], [])
        for r in l["routes"]:
            names += [s for s in r["stations"] if s not in names]

    def resolve(line, short):
        target = ALIAS.get(short, short)
        plain = {s: re.sub(r"\(.*?\)", "", s).strip() for s in order[line]}
        exact = [s for s in order[line] if plain[s] == target]
        if exact: return exact[0]
        prefix = [s for s in order[line] if plain[s].startswith(target)]
        return prefix[0] if len(prefix) == 1 else None

    runs = collections.defaultdict(list)       # (노선, 계통) → [(요일, 번호, 정차역, 통과역)]
    kinds = collections.defaultdict(set)       # (노선, 번호) → 계통 (급행이 아니면 None)
    unresolved = collections.Counter()         # 급행 열차가 지나는데 앱의 역 목록에서 못 찾은 이름
    outside = collections.Counter()            # 일반 열차만 지나는, 앱에 없는 역 (문산–임진강 등)
    for label, path in inputs:
        kind, _, day_label = label.partition("-")
        for sheet, rows in load(path).items():
            line = line_of(kind, sheet)
            if line is None: continue
            day = "holiday" if "휴일" in (day_label or sheet) else "weekday"
            # 한 시트에 표가 여러 개 있을 수 있다. "열차번호" 칸마다 그 오른쪽 열들이 열차다.
            labels = sorted((r, c) for r in rows for c, v in rows[r].items() if str(v).strip() == "열차번호")
            width = max(max(r) for r in rows.values() if r) + 1
            for head_row, name_col in labels:
                end = min([c for _, c in labels if c > name_col] + [width])
                stations = [(r, str(rows[r][name_col]).strip()) for r in sorted(rows)
                            if r > head_row and str(rows[r].get(name_col, "")).strip()]
                for c in range(name_col + 1, end):
                    digits = re.sub(r"[^0-9]", "", str(rows[head_row].get(c, "")))
                    if not digits: continue
                    seq = []
                    for r, name in stations:
                        arrive, depart = number_of(rows[r].get(c)), number_of(rows.get(r + 1, {}).get(c))
                        if arrive is not None or depart is not None: seq.append((name, arrive is not None))
                    if len(seq) < 2: continue
                    stops, passes, missing = [], [], []
                    for i, (name, arrived) in enumerate(seq):
                        if name in IGNORED: continue
                        full = resolve(line, name)
                        if full is None: missing.append(name)
                        else: (stops if arrived or i == 0 else passes).append(full)
                    name = family(line, sheet, digits) if passes else None
                    (unresolved if name else outside).update((line, m) for m in missing)
                    number = digits.zfill(4)
                    kinds[(line, number)].add(name)
                    if name: runs[(line, name)].append((day, number, stops, passes))

    if unresolved: sys.exit("앱의 역 목록에서 찾지 못한 역 이름: %s" % dict(unresolved))
    clash = sorted(k for k, v in kinds.items() if len(v) > 1)
    if clash: sys.exit("같은 번호가 급행이기도 하고 아니기도 하다(평일·휴일): %s" % clash)

    patterns = []
    for (line, name), trains in runs.items():
        seen = collections.defaultdict(lambda: {"stop": set(), "pass": set()})
        for day, number, stops, passes in trains:
            for s in stops: seen[s]["stop"].add((day, number))
            for s in passes: seen[s]["pass"].add((day, number))
        partial = {s: {day: {k: sorted(n for d, n in seen[s][k] if d == day) for k in ("stop", "pass")} for day in ("weekday", "holiday")}
                   for s in order[line] if seen[s]["stop"] and seen[s]["pass"]}
        patterns.append({"line": line, "kind": "급행", "name": name,
                         "stations": [s for s in order[line] if seen[s]["stop"]],
                         "partialStops": list(partial), "partialTrains": partial,
                         "trains": sorted({n for _, n, _, _ in trains}), "days": sorted({d for d, *_ in trains}),
                         "source": "한국철도공사 광역전철 시각표 (korail.com 열차운임/시간표, %s 기준)" % asof})

    data = json.load(open(express_path, encoding="utf-8"))
    covered = {p["line"] for p in patterns}
    rank = [l for l in order]
    data["patterns"] = sorted([p for p in data["patterns"] if p["line"] not in covered] + patterns, key=lambda p: rank.index(p["line"]))
    json.dump(data, open(express_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    if outside: print("앱에 없는 역(일반 열차만 지남, 무시):", sorted(set(outside)))
    for p in data["patterns"]:
        print(p["line"], p["name"], "| 정차", len(p["stations"]), "| 일부", p.get("partialStops") or "-", "| 열차", len(p.get("trains", [])))

main()
