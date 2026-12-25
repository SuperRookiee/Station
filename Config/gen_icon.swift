// 앱 아이콘을 그려 PNG로 저장한다.  사용법: swift Config/gen_icon.swift <출력 폴더>
// 노선 위의 역들 가운데 내릴 역 하나만 크게 강조하고, 알림이 퍼지는 고리를 하나 둘렀다.
// 앱 화면과 같은 규칙(Shared/Theme.swift)을 따른다: 그러데이션과 그림자 없이 평평한 색 판 하나,
// 그 위에 검은(다크에서는 흰) 선과 면, 강조색인 분홍은 내릴 역 한 곳에만 쓴다.
import AppKit

let size = 1024
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

struct Palette {
    /// 바탕 색 판
    let paper: UInt32
    /// 노선, 내릴 역, 고리
    let ink: UInt32
    /// 내릴 역 가운데 점
    let accent: UInt32
}

func draw(_ p: Palette, name: String) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let s = CGFloat(size)

    // 바탕: 한 가지 색으로 평평하게
    ctx.setFillColor(rgb(p.paper))
    ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))

    // 왼쪽 아래에서 오른쪽 위로 올라가는 노선
    let a = CGPoint(x: -80, y: 225), b = CGPoint(x: 590, y: 560)
    func point(_ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }

    // 알림이 퍼지는 고리 (노선 아래에 깔린다)
    let ring: CGFloat = 268
    ctx.setStrokeColor(rgb(p.ink))
    ctx.setLineWidth(18)
    ctx.strokeEllipse(in: CGRect(x: b.x - ring, y: b.y - ring, width: ring * 2, height: ring * 2))

    ctx.setLineCap(.round)
    ctx.setStrokeColor(rgb(p.ink))
    ctx.setLineWidth(88)
    ctx.move(to: a)
    ctx.addLine(to: b)
    ctx.strokePath()

    // 지나는 역: 노선에 바탕색으로 뚫린 점
    for t in [0.22, 0.50] as [CGFloat] {
        let c = point(t)
        ctx.setFillColor(rgb(p.paper))
        ctx.fillEllipse(in: CGRect(x: c.x - 27, y: c.y - 27, width: 54, height: 54))
    }

    // 내릴 역
    ctx.setFillColor(rgb(p.ink))
    ctx.fillEllipse(in: CGRect(x: b.x - 172, y: b.y - 172, width: 344, height: 344))
    ctx.setFillColor(rgb(p.accent))
    ctx.fillEllipse(in: CGRect(x: b.x - 78, y: b.y - 78, width: 156, height: 156))

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

// 라이트: 홈 화면의 경로 칸과 같은 라임 색 판에 검은 선
draw(Palette(paper: 0xDCEEB1, ink: 0x000000, accent: 0xFF3D8B), name: "icon.png")
// 다크: 앱의 다크 모드처럼 흑백을 뒤집는다
draw(Palette(paper: 0x000000, ink: 0xFFFFFF, accent: 0xFF3D8B), name: "icon-dark.png")
// 색조: 시스템이 색을 입히므로 밝기만 남긴다
draw(Palette(paper: 0x000000, ink: 0xFFFFFF, accent: 0x7A7A7A), name: "icon-tinted.png")
