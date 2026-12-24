"""급행 정차역 자료(Config/express.json)를 앱이 쓰는 Swift 파일로 만든다.

  python3 Config/gen_express.py Config/express.json Config/lines.json Station/Models/ExpressData.swift

앱의 역 목록에 없는 역 이름이 섞인 패턴은 잘못 걸러낼 위험이 있어, 그 역만 빼고 알린다.
"""
import json, re, sys

src, lines_path, out = sys.argv[1:4]
data = json.load(open(src))

def norm(name):
    name = re.sub(r"\(.*?\)", "", name).replace("·", ".").strip()
    return {"서울역": "서울"}.get(name, name)

known = {}
for line in json.load(open(lines_path)):
    known.setdefault(line["apiName"], set()).update(norm(s) for r in line["routes"] for s in r["stations"])

rows = []
for p in data["patterns"]:
    names = known.get(p["line"])
    if names is None:
        print("모르는 노선:", p["line"], p["name"]); continue
    missing = [s for s in p["stations"] if norm(s) not in names]
    if missing: print("역 목록에 없음:", p["line"], p["name"], missing)
    # 일부 열차만 서는 역은 "서는 역"에서 빼고 따로 둔다. 앱은 이런 역을 확인이 필요한 역으로 다룬다.
    partial = [s for s in p.get("partialStops", []) if norm(s) in names]
    stations = [s for s in p["stations"] if norm(s) in names and s not in partial]
    if len(stations) >= 2: rows.append((p["line"], p["kind"], p["name"], stations, partial))

with open(out, "w") as f:
    f.write("// gen_express.py가 만든 파일입니다. 직접 고치지 마세요.\n")
    f.write(f"// 자료 확인일: {data.get('fetched', '')}. 출처는 Config/express.json의 각 항목에 있습니다.\n\n")
    f.write("enum ExpressData {\n")
    f.write("    /// (노선, 종류: 급행·특급, 이름, 항상 서는 역, 일부 열차만 서는 역)\n")
    f.write("    static let patterns: [(line: String, kind: String, name: String, stations: [String], partial: [String])] = [\n")
    for line, kind, name, stations, partial in rows:
        f.write("        (" + ", ".join(json.dumps(v, ensure_ascii=False) for v in (line, kind, name)) + ", "
                + json.dumps(stations, ensure_ascii=False) + ", " + json.dumps(partial, ensure_ascii=False) + "),\n")
    f.write("    ]\n\n")
    f.write("    /// 급행이 다니지 않는 것으로 확인한 노선\n")
    f.write("    static let noExpress: Set<String> = " + json.dumps(sorted(data.get("noExpress", [])), ensure_ascii=False) + "\n}\n")
print(len(rows), "patterns")
