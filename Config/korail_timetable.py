"""코레일 광역전철 시각표(xlsx) 읽기. gen_express_korail.py와 gen_segment_times_korail.py가 함께 쓴다.

시각표 읽는 법: 역 이름이 있는 줄이 도착 시각, 바로 아랫줄이 출발(통과) 시각이다.
도착 시각이 있으면(또는 시발역이면) 정차, 출발 시각만 있으면 통과다. 시각은 하루를 1로 둔 소수다.
"""
import collections, json, re, zipfile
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
         "4서울": "서울역", "4충무": "충무로", "4동운": "동대문역사문화공원", "4동대": "동대문", "미아4": "미아사거리", "4창동": "창동", "별가람": "별내별가람",
         "시흥청": "시흥시청", "신김포": "김포공항", "신소사": "소사", "신신천": "신천", "신신현": "신현", "신초지": "초지"}
# 여객을 취급하지 않아 앱의 역 목록에 없는 곳 (신호장·연결선)
IGNORED = {"마전", "시흥연"}

def line_of(kind, sheet):
    if kind == "1호선": return "1호선"
    if kind == "안산과천": return "4호선"
    if kind == "수인분당": return "수인분당선"
    if "서해" in sheet: return "서해선"
    if "경춘" in sheet or "망우" in sheet: return "경춘선"
    return "경의중앙선" if "경의" in sheet else None

def number_of(value):
    try: return float(value)
    except (TypeError, ValueError): return None

def station_order(lines_path):
    """노선(apiName) → 앱의 역 이름 목록 (갈래를 합친 순서)"""
    order = {}
    for l in json.load(open(lines_path, encoding="utf-8")):
        names = order.setdefault(l["apiName"], [])
        for r in l["routes"]:
            names += [s for s in r["stations"] if s not in names]
    return order

def trains(inputs, order):
    """시각표의 열차를 하나씩 돌려준다.

    inputs: [("1호선-평일", 경로), ...]. 이름표는 1호선, 경의중앙, 수인분당, 안산과천 가운데 하나에 -평일/-휴일을 붙일 수 있다.
    돌려주는 값: line, sheet, day(weekday/holiday), number(4자리), points=[(앱의 역 이름 또는 None, 시각표 이름, 도착, 출발)]
    여객을 취급하지 않는 곳은 뺀다. 첫 점은 시발역이다.
    """
    plain = {line: {s: re.sub(r"\(.*?\)", "", s).strip() for s in names} for line, names in order.items()}
    def resolve(line, short):
        target = ALIAS.get(short, short)
        exact = [s for s in order[line] if plain[line][s] == target]
        if exact: return exact[0]
        prefix = [s for s in order[line] if plain[line][s].startswith(target)]
        return prefix[0] if len(prefix) == 1 else None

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
                    points = []
                    for r, name in stations:
                        arrive, depart = number_of(rows[r].get(c)), number_of(rows.get(r + 1, {}).get(c))
                        if arrive is None and depart is None or name in IGNORED: continue
                        points.append((resolve(line, name), name, arrive, depart))
                    if len(points) >= 2:
                        yield {"line": line, "sheet": sheet, "day": day, "number": digits.zfill(4), "points": points}
