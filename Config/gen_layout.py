"""노선도에 그릴 역의 도식 좌표를 만든다. 실제 위치가 아니라 읽기 좋게 놓은 자리다.

  python3 Config/gen_layout.py Config/lines.json Config/map_layout.json Station/Models/StationLayout.swift

map_layout.json에는 환승역과 꺾이는 역처럼 자리를 정해 줘야 하는 역만 적는다.
그 사이의 역은 노선의 역 순서를 따라 같은 간격으로 채운다.

  circle    2호선 순환 계통을 원 위에 같은 각도로 놓는다. `top` 역이 맨 위이고 역 순서대로 시계 방향이다.
  stations  역 이름 → [x, y]. 동쪽이 +x, 남쪽이 +y이고 원의 가운데가 원점이다.
            값은 숫자이거나 "역" / "역+1.2" 꼴의 문자열이다. 문자열은 그 역의 같은 축 값을 따른다.
            ["~", "가", "나", 0.25]는 가에서 나로 가는 곧은 선의 1/4 지점이다.
  runs      "가>나" → 자리를 정한 두 역 사이를 잇는 길의 모양. 적지 않으면 곧은 선이다.
            "vd"는 세로로 가다가 대각선, "dv"는 대각선으로 가다가 세로, "hd"·"dh"는 가로와 대각선,
            "vh"·"hv"는 세로와 가로다. 꺾이는 점을 직접 적을 수도 있다: [[x, y], ...]
            한 노선에만 쓰는 모양은 "노선:가>나"로 적는다.

안드로이드 자료는 gen_android.py가 이 파일의 build()를 불러 같은 값으로 만든다.
"""
import json, math, re, sys

SHAPES = {"vd", "dv", "hd", "dh", "vh", "hv"}


def build(lines, layout):
    """(역 이름 → (x, y), "가|나" → 가에서 나로 가는 길의 꺾이는 점들, 경고 목록)을 돌려준다."""
    warnings = []
    pos = {}
    circle_pairs = set()

    # 원 위의 역
    circle = layout.get("circle")
    if circle:
        line = next(l for l in lines if l["apiName"] == circle["line"])
        ring = line["routes"][circle.get("route", 0)]["stations"]
        cx, cy = circle["center"]
        start = ring.index(circle["top"])
        for i, name in enumerate(ring):
            angle = 2 * math.pi * (i - start) / len(ring)
            pos[name] = (cx + circle["radius"] * math.sin(angle), cy - circle["radius"] * math.cos(angle))
        for a, b in zip(ring, ring[1:] + ring[:1]):
            circle_pairs.add(frozenset((a, b)))

    # 자리를 적어 둔 역. 다른 역을 따르는 값이 있으므로 풀릴 때까지 돌린다.
    pending = dict(layout["stations"])

    def component(spec, axis, known):
        if isinstance(spec, (int, float)):
            return float(spec)
        m = re.fullmatch(r"(.+?)([+-]\d+(?:\.\d+)?)?", spec)
        name, offset = m.group(1), float(m.group(2) or 0)
        return known[name][axis] + offset if name in known else None

    def point(spec, known):
        if spec and spec[0] == "~":
            a, b = known.get(spec[1]), known.get(spec[2])
            if a is None or b is None:
                return None
            t = spec[3]
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
        x, y = component(spec[0], 0, known), component(spec[1], 1, known)
        return None if x is None or y is None else (x, y)

    while pending:
        solved = {name: p for name, spec in pending.items() if (p := point(spec, pos)) is not None}
        if not solved:
            raise SystemExit(f"자리를 풀 수 없는 역: {sorted(pending)}")
        pos.update(solved)
        for name in solved:
            del pending[name]

    all_names = {s for l in lines for r in l["routes"] for s in r["stations"]}
    for name in layout["stations"]:
        if name not in all_names:
            warnings.append(f"역 목록에 없는 역: {name}")

    runs = layout.get("runs", {})
    used_runs = set()

    def run(line_name, a, b):
        """a에서 b까지의 길(꺾이는 점 포함)"""
        for key, flipped in ((f"{line_name}:{a}>{b}", False), (f"{line_name}:{b}>{a}", True),
                             (f"{a}>{b}", False), (f"{b}>{a}", True)):
            if key in runs:
                used_runs.add(key)
                start, end = (pos[b], pos[a]) if flipped else (pos[a], pos[b])
                shape = runs[key]
                if isinstance(shape, str):
                    if shape not in SHAPES:
                        raise SystemExit(f"모르는 모양 {shape}: {key}")
                    mid = [corner(shape, start, end)]
                else:
                    mid = [point(p, pos) for p in shape]
                path = [start] + mid + [end]
                return path[::-1] if flipped else path
        return [pos[a], pos[b]]

    bends = {}
    for line in lines:
        for route in line["routes"]:
            st = route["stations"]
            fixed = [i for i, s in enumerate(st) if s in pos]
            if not fixed or fixed[0] != 0 or fixed[-1] != len(st) - 1:
                raise SystemExit(f"{line['apiName']} {route.get('label')}: 첫 역과 끝 역의 자리를 적어야 한다")
            for i, j in zip(fixed, fixed[1:]):
                if st[i] == st[j]:
                    continue
                path = run(line["apiName"], st[i], st[j])
                lengths = [math.dist(p, q) for p, q in zip(path, path[1:])]
                total = sum(lengths)
                # 사이의 역을 길을 따라 같은 간격으로 놓는다.
                at = [total * (k - i) / (j - i) for k in range(i, j + 1)]
                for k in range(i + 1, j):
                    pos[st[k]] = along(path, lengths, at[k - i])
                # 두 역 사이에 꺾이는 점이 끼어 있으면 적어 둔다.
                corners, d = [], 0.0
                for p, length in zip(path[1:-1], lengths):
                    d += length
                    corners.append((d, p))
                for k in range(i, j):
                    inside = [p for d, p in corners if at[k - i] + 1e-6 < d < at[k - i + 1] - 1e-6]
                    key, back = f"{st[k]}|{st[k + 1]}", f"{st[k + 1]}|{st[k]}"
                    if inside and key not in bends and back not in bends:
                        bends[key] = inside

    for key in runs:
        if key not in used_runs:
            warnings.append(f"쓰이지 않은 모양: {key}")
    for name in all_names - set(pos):
        warnings.append(f"자리가 없는 역: {name}")

    # 살펴볼 것: 너무 붙은 역, 가로·세로·대각선이 아닌 구간
    names = sorted(pos)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if math.dist(pos[a], pos[b]) < 0.6:
                warnings.append(f"너무 가깝다 ({math.dist(pos[a], pos[b]):.2f}): {a} · {b}")
    seen = set()
    for line in lines:
        for route in line["routes"]:
            st = route["stations"]
            for a, b in zip(st, st[1:]):
                pair = frozenset((a, b))
                if a == b or pair in seen or pair in circle_pairs:
                    continue
                seen.add(pair)
                mid = bends.get(f"{a}|{b}") or bends.get(f"{b}|{a}", [])[::-1]
                path = [pos[a]] + list(mid) + [pos[b]]
                for p, q in zip(path, path[1:]):
                    angle = math.degrees(math.atan2(q[1] - p[1], q[0] - p[0])) % 45
                    if min(angle, 45 - angle) > 4:
                        warnings.append(f"비스듬한 구간 ({line['apiName']}): {a} → {b} "
                                        f"dx={q[0] - p[0]:.2f} dy={q[1] - p[1]:.2f}")
    points = {name: (round(x, 3), round(y, 3)) for name, (x, y) in pos.items() if name in all_names}
    bends = {key: [(round(x, 3), round(y, 3)) for x, y in value] for key, value in bends.items()}
    return points, bends, warnings


def corner(shape, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    sx, sy = math.copysign(1, dx), math.copysign(1, dy)
    if shape == "vd": return (a[0], b[1] - sy * abs(dx))
    if shape == "dv": return (b[0], a[1] + sy * abs(dx))
    if shape == "hd": return (b[0] - sx * abs(dy), a[1])
    if shape == "dh": return (a[0] + sx * abs(dy), b[1])
    if shape == "vh": return (a[0], b[1])
    return (b[0], a[1])


def along(path, lengths, d):
    for p, q, length in zip(path, path[1:], lengths):
        if d <= length or q is path[-1]:
            t = d / length if length else 0
            return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
        d -= length


if __name__ == "__main__":
    lines_path, layout_path, out_path = sys.argv[1:4]
    points, bends, warnings = build(json.load(open(lines_path, encoding="utf-8")),
                                    json.load(open(layout_path, encoding="utf-8")))
    out = ["// gen_layout.py가 만든 파일입니다. 직접 고치지 마세요.",
           "// 원본: Config/map_layout.json (환승역과 꺾이는 역의 자리). 실제 위치가 아닌 도식 좌표다.",
           "",
           "enum StationLayout {",
           "    /// 역 이름 → 노선도 위의 자리. 동쪽이 +x, 남쪽이 +y이고 2호선 원의 가운데가 원점이다.",
           "    static let points: [String: (x: Double, y: Double)] = ["]
    for name in sorted(points):
        out.append(f'        "{name}": ({points[name][0]}, {points[name][1]}),')
    out += ["    ]",
            "",
            "    /// \"가|나\" → 가에서 나로 가는 선이 꺾이는 점들. 여기에 없는 구간은 곧은 선이다.",
            "    static let bends: [String: [(x: Double, y: Double)]] = ["]
    for key in sorted(bends):
        out.append(f'        "{key}": [' + ", ".join(f"({x}, {y})" for x, y in bends[key]) + "],")
    out += ["    ]", "}", ""]
    open(out_path, "w", encoding="utf-8").write("\n".join(out))
    for w in warnings:
        print("경고:", w, file=sys.stderr)
    print(f"{out_path}: 역 {len(points)}곳, 꺾이는 구간 {len(bends)}곳, 경고 {len(warnings)}건")
