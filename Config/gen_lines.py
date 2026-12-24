"""lines.json → Subway/Models/LineCatalog.swift"""
import json, sys
src, dst = sys.argv[1], sys.argv[2]
data = json.load(open(src, encoding="utf-8"))
out = ["// 생성 파일: 역 목록 원본(lines.json)에서 만들어진다. 직접 고치지 말 것.", "",
       "enum LineCatalog {",
       "    /// 운행 계통별 역 순서. 같은 노선의 지선은 `line`이 같은 항목으로 따로 들어 있다.",
       "    /// `oneWay`인 계통은 첫 역에서 끝 역 쪽으로만 달리고, 같은 역이 두 번 나올 수 있다(6호선 응암순환).",
       "    static let routes: [(line: String, label: String, isLoop: Bool, oneWay: Bool, stations: [String])] = ["]
for line in data:
    for route in line["routes"]:
        st = route["stations"]
        one_way = bool(route.get("oneWay"))
        assert one_way or len(set(st)) == len(st), (line["apiName"], route["label"])
        loop = "true" if route["label"] == "순환" else "false"
        out.append(f'        (line: "{line["apiName"]}", label: "{route["label"]}", isLoop: {loop}, oneWay: {"true" if one_way else "false"}, stations: [')
        for i in range(0, len(st), 8):
            out.append("            " + ", ".join(f'"{s}"' for s in st[i:i+8]) + ",")
        out.append("        ]),")
out += ["    ]", "}", ""]
open(dst, "w", encoding="utf-8").write("\n".join(out))
print(sum(len(r["stations"]) for l in data for r in l["routes"]), "stations,", sum(len(l["routes"]) for l in data), "routes")
