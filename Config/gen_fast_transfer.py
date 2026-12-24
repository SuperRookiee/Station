"""빠른 환승 자료(Config/fast_transfer.json)를 앱이 쓰는 Swift 파일로 만든다.

  python3 Config/gen_fast_transfer.py Config/fast_transfer.json Station/Models/FastTransferData.swift

원본: 서울교통공사_서울 도시철도 환승정보 (공공데이터포털 https://www.data.go.kr/data/15098252/fileData.do, 이용허락범위 제한 없음)
"""
import json, re, sys

src, out = sys.argv[1:3]
data = json.load(open(src))
rows = {}
for e in data["entries"]:
    door = e["door"]
    if not re.fullmatch(r"\d{1,2}-\d", door):   # "All-All"처럼 칸을 가리지 않는 경우는 뺀다.
        continue
    car, n = door.split("-")
    if int(n) > 4:   # 한 칸에 문은 네 개다. 그보다 큰 값은 원본 오류로 보고 뺀다.
        continue
    rows[(e["line"], e["station"], e["toward"], e["transferTo"], e["transferToward"])] = door

with open(out, "w") as f:
    f.write("// gen_fast_transfer.py가 만든 파일입니다. 직접 고치지 마세요.\n")
    f.write("// 원본: 서울교통공사_서울 도시철도 환승정보 (공공데이터포털, 이용허락범위 제한 없음)\n\n")
    f.write("enum FastTransferData {\n")
    f.write("    /// (타고 온 노선, 환승역, 진행 방향의 다음 역, 갈아탈 노선, 갈아탈 방향의 다음 역, 내릴 칸-문)\n")
    f.write("    static let rows: [(String, String, String, String, String, String)] = [\n")
    for key in sorted(rows):
        f.write("        (" + ", ".join(json.dumps(v, ensure_ascii=False) for v in (*key, rows[key])) + "),\n")
    f.write("    ]\n}\n")
print(len(rows), "rows")
