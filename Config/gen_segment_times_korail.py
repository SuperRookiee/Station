"""코레일 광역전철 시각표(xlsx)에서 역 사이 운행 시간을 뽑아 Config/segment_times.json에 더한다.

  python3 -I Config/gen_segment_times_korail.py Config/lines.json Config/segment_times.json "2026.9.1." \
      1호선-평일=<xlsx> 1호선-휴일=<xlsx> 경의중앙-평일=<xlsx> 경의중앙-휴일=<xlsx> 수인분당=<xlsx> 안산과천=<xlsx>
  python3 Config/gen_segment_times.py Config/segment_times.json Config/lines.json Station/Models/SegmentTimeData.swift

- segments: 모든 역에 서는 열차의 "앞 역 출발 → 다음 역 도착" 시간의 중앙값. 이미 다른 출처의 값이 있는 구간은 건드리지 않는다.
- expressSegments: 급행(지나는 역이 있는 열차)의 "앞 역 출발·통과 → 다음 역 출발·통과" 시간의 중앙값을 급행 계통별로 낸 것.
  계통 이름은 Config/express.json의 name과 같다. 다음 역에 서는 계통이라면 그 역의 정차 시간이 들어 있다.
두 역이 앱의 역 목록에서 이웃한 구간만 쓴다.
"""
import collections, json, os, statistics, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # -I로 돌려도 옆의 모듈을 찾도록
import korail_timetable
from gen_express_korail import family

TAG = "korail"

def main():
    lines_path, out_path, asof = sys.argv[1:4]
    inputs = [a.split("=", 1) for a in sys.argv[4:]]
    order = korail_timetable.station_order(lines_path)
    adjacent = {}   # (노선, a, b) → 앱의 역 순서대로 적은 (a, b)
    for l in json.load(open(lines_path, encoding="utf-8")):
        for r in l["routes"]:
            st = r["stations"]
            for a, b in list(zip(st, st[1:])) + ([(st[-1], st[0])] if r["label"] == "순환" else []):
                adjacent.setdefault((l["apiName"], a, b), (a, b)); adjacent.setdefault((l["apiName"], b, a), (a, b))

    def gap(start, end):
        seconds = round((end - start) * 86400)
        if seconds < 0: seconds += 86400          # 자정을 넘는 열차
        return seconds if 30 <= seconds <= 20 * 60 else None

    normal, express = collections.defaultdict(list), collections.defaultdict(list)
    for train in korail_timetable.trains(inputs, order):
        points = train["points"]
        skips = any(arrive is None for _, _, arrive, _ in points[1:])
        for (a, _, a_arrive, a_depart), (b, _, b_arrive, b_depart) in zip(points, points[1:]):
            key = adjacent.get((train["line"], a, b))
            if key is None: continue
            if skips:
                start = a_depart if a_depart is not None else a_arrive
                end = b_depart if b_depart is not None else b_arrive
                name = family(train["line"], train["sheet"], train["number"])
                if name is None: continue
                target, slot = express, (train["line"], name) + key
            else:
                start, end, target, slot = a_depart, b_arrive, normal, (train["line"],) + key
            seconds = gap(start, end) if start is not None and end is not None else None
            if seconds is not None: target[slot].append(seconds)

    data = json.load(open(out_path, encoding="utf-8"))
    kept = [s for s in data["segments"] if s.get("src") != TAG]
    have = {(s["line"], s["from"], s["to"]) for s in kept} | {(s["line"], s["to"], s["from"]) for s in kept}
    added = [{"line": line, "from": a, "to": b, "seconds": round(statistics.median(v)), "src": TAG}
             for (line, a, b), v in normal.items() if (line, a, b) not in have]
    data["segments"] = kept + added
    data["expressSegments"] = [{"line": line, "pattern": name, "from": a, "to": b, "seconds": round(statistics.median(v)), "src": TAG}
                               for (line, name, a, b), v in express.items()]
    data["korailSource"] = "한국철도공사 광역전철 시각표 (korail.com 열차운임/시간표, %s 기준)에서 계산" % asof
    json.dump(data, open(out_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    # 이미 값이 있던 구간으로 계산이 맞는지 견준다.
    old = {(s["line"], s["from"], s["to"]): s["seconds"] for s in kept}
    diffs = [round(statistics.median(v)) - old[k] for k, v in normal.items() if k in old]
    print("더한 구간", len(added), "| 급행 구간", len(data["expressSegments"]))
    if diffs:
        print("기존 값과 겹치는 구간", len(diffs), "| 차이 중앙값", statistics.median(diffs), "초 | 60초 넘게 다른 구간", sum(abs(d) > 60 for d in diffs))
    counts = collections.Counter(s["line"] for s in added)
    total = collections.Counter(line for (line, a, b), pair in adjacent.items() if (a, b) == pair)
    filled = collections.Counter(s["line"] for s in data["segments"])
    for line in total: print(" ", line, "구간", total[line], "| 값 있음", filled[line], "| 이번에 더함", counts[line])

main()
