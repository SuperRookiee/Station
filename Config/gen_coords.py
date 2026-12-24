"""OpenStreetMap에서 받은 역 좌표를 앱의 역 목록에 맞춰 Swift 파일로 만든다.

  python3 Config/gen_coords.py <overpass 결과.json> Config/lines.json Station/Models/StationCoordinates.swift

받는 법 (Overpass API, 범위는 연천–신창–인천공항–춘천을 덮는다):
  curl -A "station-coords-script/1.0" -o osm.json https://overpass-api.de/api/interpreter --data-urlencode \\
    'data=[out:json][timeout:120];(node["railway"~"^(station|halt|stop)$"](36.6,126.3,38.25,127.9);node["public_transport"="station"]["subway"="yes"](36.6,126.3,38.25,127.9););out body;'

좌표 원본: © OpenStreetMap contributors (ODbL). Overpass API로 수도권 범위의 railway=station/halt/stop 노드를 받은 것.
같은 이름의 역이 여럿이면(신촌, 양평 등) 그 노선의 앞뒤 역과 가장 가까운 것을 고른다.
"""
import json, math, re, sys

osm_path, lines_path, out_path = sys.argv[1:4]

def norm(name):
    name = re.sub(r"\(.*?\)", "", name or "").strip()
    name = name.replace("·", ".")
    if name.endswith("역") and len(name) > 2: name = name[:-1]
    return {"서울": "서울역"}.get(name, name)

def dist(a, b):
    lat = math.radians((a[0] + b[0]) / 2)
    return math.hypot((a[0] - b[0]) * 111.0, (a[1] - b[1]) * 111.0 * math.cos(lat))

cands = {}
for e in json.load(open(osm_path))["elements"]:
    t = e.get("tags", {})
    for key in ("name", "name:ko"):
        if t.get(key):
            rank = 0 if t.get("railway") == "station" else 1
            cands.setdefault(norm(t[key]), []).append((rank, (e["lat"], e["lon"])))

routes = [r["stations"] for line in json.load(open(lines_path)) for r in line["routes"]]

chosen, missing = {}, []
for _ in range(3):   # 이웃 역이 정해질수록 동명이역 선택이 정확해진다.
    for stations in routes:
        for i, name in enumerate(stations):
            options = cands.get(norm(name))
            if not options:
                if name not in missing: missing.append(name)
                continue
            near = [chosen[s] for s in stations[max(0, i - 2):i + 3] if s != name and s in chosen]
            if near:
                center = (sum(p[0] for p in near) / len(near), sum(p[1] for p in near) / len(near))
                best = min(options, key=lambda o: (round(dist(o[1], center) / 0.3), o[0], dist(o[1], center)))
            else:
                best = min(options, key=lambda o: o[0])
            chosen[name] = best[1]

# 앞뒤 역에서 지나치게 먼 좌표는 잘못 맞춘 것일 수 있어 알린다.
suspicious = []
for stations in routes:
    for a, b in zip(stations, stations[1:]):
        if a in chosen and b in chosen and dist(chosen[a], chosen[b]) > 12:
            suspicious.append((a, b, round(dist(chosen[a], chosen[b]), 1)))

with open(out_path, "w") as f:
    f.write("// gen_coords.py가 만든 파일입니다. 직접 고치지 마세요.\n")
    f.write("// 좌표 원본: © OpenStreetMap contributors (ODbL)\n\n")
    f.write("enum StationCoordinates {\n    /// 역 이름 → (위도, 경도)\n    static let all: [String: (lat: Double, lon: Double)] = [\n")
    for name in sorted(chosen):
        lat, lon = chosen[name]
        f.write(f'        "{name}": ({lat:.5f}, {lon:.5f}),\n')
    f.write("    ]\n}\n")

print("matched", len(chosen), "missing", len(missing), missing)
print("suspicious", suspicious)
