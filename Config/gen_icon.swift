// 앱 아이콘을 그려 PNG로 저장한다.  사용법: swift Config/gen_icon.swift <출력 폴더>
// 노선도 한 조각이다: 세 노선(초록·파랑·주황)이 한 환승역에서 만난다.
// 노선 색은 앱에서 쓰는 2호선·1호선·3호선의 색이고, 다크에서는 어두운 바탕에 묻히지 않게 밝힌다.
import AppKit

let size = 1024
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

struct Palette {
    /// 바탕
    let paper: UInt32
    /// 가로, 세로, 비스듬한 노선
    let across: UInt32
    let down: UInt32
    let slant: UInt32
    /// 환승역의 테두리와 안쪽
    let ring: UInt32
    let hub: UInt32
}

func draw(_ p: Palette, name: String) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let s = CGFloat(size), mid = s / 2

    ctx.setFillColor(rgb(p.paper))
    ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))

    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(96)
    func line(_ color: UInt32, _ points: [CGPoint]) {
        ctx.setStrokeColor(rgb(color))
        ctx.move(to: points[0])
        points.dropFirst().forEach { ctx.addLine(to: $0) }
        ctx.strokePath()
    }
    // 비스듬한 노선이 맨 아래, 그 위로 세로, 가로 순서로 겹친다. 모두 아이콘 밖까지 이어진다.
    line(p.slant, [CGPoint(x: -60, y: 180), CGPoint(x: 260, y: 180), CGPoint(x: 764, y: 844), CGPoint(x: 1084, y: 844)])
    line(p.down, [CGPoint(x: mid, y: -60), CGPoint(x: mid, y: s + 60)])
    line(p.across, [CGPoint(x: -60, y: mid), CGPoint(x: s + 60, y: mid)])

    // 환승역
    ctx.setFillColor(rgb(p.ring))
    ctx.fillEllipse(in: CGRect(x: mid - 168, y: mid - 168, width: 336, height: 336))
    ctx.setFillColor(rgb(p.hub))
    ctx.fillEllipse(in: CGRect(x: mid - 112, y: mid - 112, width: 224, height: 224))

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

// 라이트: 밝은 바탕에 노선 색 그대로, 환승역은 검은 테두리에 흰 안쪽
draw(Palette(paper: 0xF7F7F9, across: 0x00A84D, down: 0x0052A4, slant: 0xEF7C1C, ring: 0x111111, hub: 0xFFFFFF), name: "icon.png")
// 다크: 검은 바탕, 파랑은 밝히고 환승역은 흰 테두리에 검은 안쪽
draw(Palette(paper: 0x0B0B0D, across: 0x12B866, down: 0x3D8BFF, slant: 0xFF9A3D, ring: 0xFFFFFF, hub: 0x0B0B0D), name: "icon-dark.png")
// 색조: 시스템이 색을 입히므로 밝기만 남긴다. 세 노선은 밝기로 구분한다.
draw(Palette(paper: 0x000000, across: 0xB4B4B4, down: 0x6E6E6E, slant: 0x8E8E8E, ring: 0xFFFFFF, hub: 0x000000), name: "icon-tinted.png")
