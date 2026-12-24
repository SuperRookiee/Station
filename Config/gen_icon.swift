// 앱 아이콘을 그려 PNG로 저장한다.  사용법: swift Config/gen_icon.swift <출력 폴더>
// 노선 위의 역들 가운데 내릴 역 하나만 크게 강조하고, 알림이 퍼지는 모양을 둘렀다.
import AppKit

let size = 1024
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

struct Palette {
    let top: UInt32, bottom: UInt32, line: UInt32, dot: UInt32, accent: UInt32
}

func draw(_ p: Palette, name: String) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let s = CGFloat(size)

    // 바탕
    let gradient = CGGradient(colorsSpace: space, colors: [rgb(p.top), rgb(p.bottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

    // 왼쪽 아래에서 오른쪽 위로 올라가는 노선
    let a = CGPoint(x: -80, y: 225), b = CGPoint(x: 590, y: 560)
    func point(_ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }

    // 알림이 퍼지는 고리 (노선 아래에 깔린다)
    for (radius, alpha) in [(245, 0.38), (335, 0.18)] as [(CGFloat, CGFloat)] {
        ctx.setStrokeColor(rgb(p.accent, alpha))
        ctx.setLineWidth(34)
        ctx.strokeEllipse(in: CGRect(x: b.x - radius, y: b.y - radius, width: radius * 2, height: radius * 2))
    }

    ctx.setLineCap(.round)
    ctx.setStrokeColor(rgb(p.line))
    ctx.setLineWidth(84)
    ctx.move(to: a)
    ctx.addLine(to: b)
    ctx.strokePath()

    // 지나는 역
    for t in [0.22, 0.50] as [CGFloat] {
        let c = point(t)
        ctx.setFillColor(rgb(p.dot))
        ctx.fillEllipse(in: CGRect(x: c.x - 44, y: c.y - 44, width: 88, height: 88))
    }

    // 내릴 역
    ctx.setFillColor(rgb(p.dot))
    ctx.fillEllipse(in: CGRect(x: b.x - 170, y: b.y - 170, width: 340, height: 340))
    ctx.setFillColor(rgb(p.accent))
    ctx.fillEllipse(in: CGRect(x: b.x - 104, y: b.y - 104, width: 208, height: 208))

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

draw(Palette(top: 0x1E2A5A, bottom: 0x0B1026, line: 0x2FBF71, dot: 0xFFFFFF, accent: 0xFF8A1F), name: "icon.png")
draw(Palette(top: 0x10152B, bottom: 0x04060F, line: 0x2FBF71, dot: 0xF2F4F8, accent: 0xFF8A1F), name: "icon-dark.png")
draw(Palette(top: 0x2A2A2A, bottom: 0x101010, line: 0x8A8A8A, dot: 0xFFFFFF, accent: 0xC8C8C8), name: "icon-tinted.png")
