"""급행 정차역 자료(Config/express.json)를 앱이 쓰는 Swift 파일로 만든다.

  python3 Config/gen_express.py Config/express.json Config/lines.json Station/Models/ExpressData.swift

앱의 역 목록에 없는 역 이름이 섞인 패턴은 잘못 걸러낼 위험이 있어, 그 역만 빼고 알린다.
"""
import json, re, sys

src, lines_path, out = sys.argv[1:4]
data = json.load(open(src, encoding="utf-8"))

def norm(name):
    name = re.sub(r"\(.*?\)", "", name).replace("·", ".").strip()
    return {"서울역": "서울"}.get(name, name)

known = {}
for line in json.load(open(lines_path, encoding="utf-8")):
    known.setdefault(line["apiName"], set()).update(norm(s) for r in line["routes"] for s in r["stations"])

def q(value): return json.dumps(value, ensure_ascii=False)

rows = []
for p in data["patterns"]:
    names = known.get(p["line"])
    if names is None:
        print("모르는 노선:", p["line"], p["name"]); continue
    missing = [s for s in p["stations"] if norm(s) not in names]
    if missing: print("역 목록에 없음:", p["line"], p["name"], missing)
    # 일부 열차만 서는 역은 "서는 역"에서 빼고 따로 둔다. 앱은 열차 번호로 가릴 수 없으면 확인이 필요한 역으로 다룬다.
    partial = [s for s in p.get("partialStops", []) if norm(s) in names]
    stations = [s for s in p["stations"] if norm(s) in names and s not in partial]
    if len(stations) >= 2: rows.append((p, stations, partial))

with open(out, "w", encoding="utf-8") as f:
    f.write("// gen_express.py가 만든 파일입니다. 직접 고치지 마세요.\n")
    f.write(f"// 자료 확인일: {data.get('fetched', '')}. 출처는 Config/express.json의 각 항목에 있습니다.\n\n")
    f.write("enum ExpressData {\n")
    f.write("    /// 일부 열차만 서는 역에 대해, 시각표에서 그 역에 서는 열차 번호와 지나는 열차 번호\n")
    f.write("    struct Partial {\n        let weekdayStop: Set<String>\n        let weekdayPass: Set<String>\n        let holidayStop: Set<String>\n        let holidayPass: Set<String>\n    }\n\n")
    f.write("    struct Pattern {\n        let line: String\n        /// 급행 또는 특급\n        let kind: String\n        let name: String\n")
    f.write("        /// 이 계통의 열차가 모두 서는 역\n        let stations: [String]\n        /// 일부 열차만 서는 역\n        let partial: [String]\n")
    f.write("        /// 이 계통에 속한 열차 번호(실시간 자료의 형식). 비어 있으면 번호로 가릴 수 없다.\n        let trains: Set<String>\n")
    f.write("        let partialTrains: [String: Partial]\n    }\n\n")
    f.write("    static let patterns: [Pattern] = [\n")
    for p, stations, partial in rows:
        f.write(f"        Pattern(line: {q(p['line'])}, kind: {q(p['kind'])}, name: {q(p['name'])},\n")
        f.write(f"                stations: {q(stations)},\n")
        f.write(f"                partial: {q(partial)},\n")
        f.write(f"                trains: {q(p.get('trains', []))},\n")
        f.write("                partialTrains: [")
        details = {s: v for s, v in p.get("partialTrains", {}).items() if s in partial}
        if not details: f.write(":]),\n")
        else:
            f.write("\n")
            for s, v in details.items():
                f.write(f"                    {q(s)}: Partial(weekdayStop: {q(v['weekday']['stop'])}, weekdayPass: {q(v['weekday']['pass'])},\n")
                f.write(f"                        holidayStop: {q(v['holiday']['stop'])}, holidayPass: {q(v['holiday']['pass'])}),\n")
            f.write("                ]),\n")
    f.write("    ]\n\n")
    f.write("    /// 급행이 다니지 않는 것으로 확인한 노선\n")
    f.write("    static let noExpress: Set<String> = " + q(sorted(data.get("noExpress", []))) + "\n}\n")
print(len(rows), "patterns")
