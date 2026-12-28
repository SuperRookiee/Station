"""원본 자료(Config/*.json)를 안드로이드 앱이 읽는 자료 파일로 만든다.

  python3 Config/gen_android.py Config Station/Models/StationCoordinates.swift android/core/src/main/resources/data

iOS 쪽 생성 스크립트(gen_lines.py, gen_express.py, gen_fast_transfer.py, gen_segment_times.py)와 같은 규칙으로 거른다.
규칙을 바꿀 때는 양쪽을 함께 고쳐야 두 앱이 같은 자료를 쓴다.
역 좌표는 원본(OpenStreetMap 내려받기 결과)이 저장소에 없어서, gen_coords.py가 만든 Swift 파일에서 읽는다.
노선도의 도식 좌표는 gen_layout.py의 build()를 그대로 불러 iOS와 같은 값을 쓴다.
"""
import json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_layout import build as build_layout

config, coords_swift, out_dir = sys.argv[1:4]

def load(name):
    return json.load(open(os.path.join(config, name), encoding="utf-8"))

def save(name, value):
    path = os.path.join(out_dir, name)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(value, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    return path

os.makedirs(out_dir, exist_ok=True)
lines = load("lines.json")

# 역 목록 (gen_lines.py)
routes = []
for line in lines:
    for route in line["routes"]:
        st = route["stations"]
        one_way = bool(route.get("oneWay"))
        assert one_way or len(set(st)) == len(st), (line["apiName"], route["label"])
        routes.append({"line": line["apiName"], "label": route["label"], "isLoop": route["label"] == "순환",
                       "oneWay": one_way, "stations": st})
save("lines.json", routes)

# 급행 정차역 (gen_express.py)
def norm(name):
    name = re.sub(r"\(.*?\)", "", name).replace("·", ".").strip()
    return {"서울역": "서울"}.get(name, name)

known = {}
for line in lines:
    known.setdefault(line["apiName"], set()).update(norm(s) for r in line["routes"] for s in r["stations"])

express = load("express.json")
patterns = []
for p in express["patterns"]:
    names = known.get(p["line"])
    if names is None:
        print("모르는 노선:", p["line"], p["name"]); continue
    missing = [s for s in p["stations"] if norm(s) not in names]
    if missing: print("역 목록에 없음:", p["line"], p["name"], missing)
    partial = [s for s in p.get("partialStops", []) if norm(s) in names]
    stations = [s for s in p["stations"] if norm(s) in names and s not in partial]
    if len(stations) < 2: continue
    details = {s: {"weekdayStop": v["weekday"]["stop"], "weekdayPass": v["weekday"]["pass"],
                   "holidayStop": v["holiday"]["stop"], "holidayPass": v["holiday"]["pass"]}
               for s, v in p.get("partialTrains", {}).items() if s in partial}
    patterns.append({"line": p["line"], "kind": p["kind"], "name": p["name"], "stations": stations, "partial": partial,
                     "trains": p.get("trains", []), "partialTrains": details})
save("express.json", {"patterns": patterns, "noExpress": sorted(express.get("noExpress", []))})

# 빠른 환승 (gen_fast_transfer.py)
doors = {}
for e in load("fast_transfer.json")["entries"]:
    door = e["door"]
    if not re.fullmatch(r"\d{1,2}-\d", door): continue   # "All-All"처럼 칸을 가리지 않는 경우는 뺀다.
    if int(door.split("-")[1]) > 4: continue             # 한 칸에 문은 네 개다. 그보다 큰 값은 원본 오류로 보고 뺀다.
    doors[(e["line"], e["station"], e["toward"], e["transferTo"], e["transferToward"])] = door
save("fast_transfer.json", [[*key, doors[key]] for key in sorted(doors)])

# 역 사이 소요 시간 (gen_segment_times.py)
adjacent = set()
for line in lines:
    for route in line["routes"]:
        st = route["stations"]
        pairs = list(zip(st, st[1:])) + ([(st[-1], st[0])] if route["label"] == "순환" else [])
        for a, b in pairs:
            adjacent.add((line["apiName"], a, b)); adjacent.add((line["apiName"], b, a))

times = load("segment_times.json")
def usable(items):
    return [s for s in items if (s["line"], s["from"], s["to"]) in adjacent]

seconds = {f'{s["line"]}|{s["from"]}|{s["to"]}': s["seconds"] for s in usable(times["segments"])}
express_seconds = {f'{s["line"]}|{s["pattern"]}|{s["from"]}|{s["to"]}': s["seconds"] for s in usable(times.get("expressSegments", []))}
save("segment_times.json", {"seconds": seconds, "express": express_seconds})

# 역 좌표 (gen_coords.py가 만든 Swift 파일에서 읽는다). 좌표 원본: © OpenStreetMap contributors (ODbL)
coords = {}
for name, lat, lon in re.findall(r'^\s*"([^"]+)": \(([\d.]+), ([\d.]+)\),$', open(coords_swift, encoding="utf-8").read(), re.M):
    coords[name] = [float(lat), float(lon)]
save("coordinates.json", coords)

# 노선도의 도식 좌표 (gen_layout.py)
points, bends, warnings = build_layout(lines, load("map_layout.json"))
for w in warnings:
    print("경고:", w, file=sys.stderr)
save("layout.json", {"points": {name: list(points[name]) for name in sorted(points)},
                     "bends": {key: [list(p) for p in bends[key]] for key in sorted(bends)}})

print(len(routes), "routes,", len(patterns), "patterns,", len(doors), "transfer rows,",
      len(seconds), "segments,", len(express_seconds), "express segments,", len(coords), "coordinates,",
      len(points), "layout points")
