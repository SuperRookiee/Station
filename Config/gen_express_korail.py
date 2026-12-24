"""코레일 전동열차 시각표(xlsx)에서 급행 정차역을 뽑아 Config/express.json의 코레일 노선 항목을 바꾼다.
9호선·공항철도처럼 코레일 시각표에 없는 노선의 항목은 그대로 둔다. 시각표가 바뀌면 다시 돌린다.

시각표는 korail.com → 승차권 → 열차운임/시간표의 "광역전철" 게시물에서 받는다.

  python3 -I Config/gen_express_korail.py Config/lines.json Config/express.json "2026.9.1." \
      1호선-평일=<xlsx> 1호선-휴일=<xlsx> 경의중앙-평일=<xlsx> 경의중앙-휴일=<xlsx> 수인분당=<xlsx> 안산과천=<xlsx>
  python3 Config/gen_express.py Config/express.json Config/lines.json Station/Models/ExpressData.swift

지나는 역이 하나라도 있는 열차만 급행으로 친다. 열차 번호는 K를 떼고 4자리로 맞춘다(실시간 자료의 형식).
"""
import collections, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # -I로 돌려도 옆의 모듈을 찾도록
import korail_timetable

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

def main():
    lines_path, express_path, asof = sys.argv[1:4]
    inputs = [a.split("=", 1) for a in sys.argv[4:]]
    order = korail_timetable.station_order(lines_path)

    runs = collections.defaultdict(list)       # (노선, 계통) → [(요일, 번호, 정차역, 통과역)]
    kinds = collections.defaultdict(set)       # (노선, 번호) → 계통 (급행이 아니면 None)
    unresolved = collections.Counter()         # 급행 열차가 지나는데 앱의 역 목록에서 못 찾은 이름
    outside = collections.Counter()            # 일반 열차만 지나는, 앱에 없는 역 (문산–임진강 등)
    for train in korail_timetable.trains(inputs, order):
        line, stops, passes, missing = train["line"], [], [], []
        for i, (full, short, arrive, _) in enumerate(train["points"]):
            if full is None: missing.append(short)
            else: (stops if arrive is not None or i == 0 else passes).append(full)
        name = family(line, train["sheet"], train["number"]) if passes else None
        (unresolved if name else outside).update((line, m) for m in missing)
        kinds[(line, train["number"])].add(name)
        if name: runs[(line, name)].append((train["day"], train["number"], stops, passes))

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

if __name__ == "__main__": main()
