"""역 간 소요 시간 자료(Config/segment_times.json)를 앱이 쓰는 Swift 파일로 만든다.

  python3 Config/gen_segment_times.py Config/segment_times.json Config/lines.json Station/Models/SegmentTimeData.swift

앱의 역 목록에서 이웃하지 않은 두 역의 값은 쓰이지 않으므로 빼고 알린다.
"""
import json, sys

src, lines_path, out = sys.argv[1:4]
data = json.load(open(src, encoding="utf-8"))

adjacent = set()
for line in json.load(open(lines_path, encoding="utf-8")):
    for route in line["routes"]:
        st = route["stations"]
        pairs = list(zip(st, st[1:])) + ([(st[-1], st[0])] if route["label"] == "순환" else [])
        for a, b in pairs:
            adjacent.add((line["apiName"], a, b)); adjacent.add((line["apiName"], b, a))

def usable(items):
    rows = []
    for s in items:
        if (s["line"], s["from"], s["to"]) in adjacent: rows.append(s)
        else: print("이웃한 역이 아님:", s["line"], s["from"], s["to"])
    return rows

rows, express = usable(data["segments"]), usable(data.get("expressSegments", []))

with open(out, "w", encoding="utf-8") as f:
    f.write("// gen_segment_times.py가 만든 파일입니다. 직접 고치지 마세요.\n")
    f.write("// 출처: " + data["source"] + "\n")
    if data.get("korailSource"): f.write("//       " + data["korailSource"] + "\n")
    f.write("\n")
    f.write("enum SegmentTimeData {\n")
    f.write("    /// \"노선|역|이웃 역\" → 두 역 사이 운행 시간(초). 정차 시간은 들어 있지 않다.\n")
    f.write("    static let seconds: [String: Int] = [\n")
    for s in rows:
        f.write(f'        "{s["line"]}|{s["from"]}|{s["to"]}": {s["seconds"]},\n')
    f.write("    ]\n\n")
    f.write("    /// \"노선|급행 계통|역|이웃 역\" → 그 계통의 급행이 두 역 사이를 가는 시간(초).\n")
    f.write("    /// 앞 역을 떠나거나 지난 때부터 다음 역을 떠나거나 지날 때까지라, 다음 역에 서는 계통이면 정차 시간이 들어 있다.\n")
    f.write("    static let express: [String: Int] = [\n")
    for s in express:
        f.write(f'        "{s["line"]}|{s["pattern"]}|{s["from"]}|{s["to"]}": {s["seconds"]},\n')
    f.write("    ]\n}\n")
print(len(rows), "segments,", len(express), "express segments")
