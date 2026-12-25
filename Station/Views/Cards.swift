import SwiftUI

/// 색 판 색 동그라미에 아이콘을 넣은 것. 설정 목록의 줄마다 하나씩 붙는다.
struct IconBubble: View {
    let systemName: String
    var color: Color = Theme.blockExtra
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.47, weight: .medium))
            .foregroundStyle(Theme.onBlock)
            .frame(width: size, height: size)
            .background(color, in: Circle())
            .accessibilityHidden(true)
    }
}

/// 설정 목록의 한 줄에 쓰는 이름표: 아이콘, 제목, 작은 설명.
struct SettingLabel: View {
    let icon: String
    var color: Color = Theme.blockExtra
    let title: String
    var subtitle: String?

    var body: some View {
        // Label은 글씨가 큰 설정에서 둘째 줄을 아이콘 밑으로 흘려보내므로, 아이콘과 글을 직접 나란히 놓는다.
        HStack(spacing: 12) {
            IconBubble(systemName: icon, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.font(.caption))
                        .foregroundStyle(Theme.ink)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            // 줄 사이의 선은 글이 시작하는 자리부터 긋는다.
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 줄 오른쪽 끝의 화살표.
struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(Theme.font(.footnote).weight(.medium))
            .foregroundStyle(Theme.ink)
            .accessibilityHidden(true)
    }
}

/// 앱 아이콘을 작게 그린 것: 세 노선이 한 환승역에서 만나는 노선도 조각.
/// 아이콘 그림 파일은 앱 안에서 불러올 수 없어서 같은 모양을 직접 그린다. (`Config/gen_icon.swift`와 같은 좌표)
struct AppMark: View {
    var size: CGFloat = 30
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        Canvas { context, canvas in
            let unit = canvas.width / 1024
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
            func line(_ hex: UInt32, _ points: [CGPoint]) {
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(Color(lineHex: hex)), style: StrokeStyle(lineWidth: 96 * unit, lineCap: .round, lineJoin: .round))
            }
            line(dark ? 0xFF9A3D : 0xEF7C1C, [point(-60, 844), point(260, 844), point(764, 180), point(1084, 180)])
            line(dark ? 0x3D8BFF : 0x0052A4, [point(512, -60), point(512, 1084)])
            line(dark ? 0x12B866 : 0x00A84D, [point(-60, 512), point(1084, 512)])
            let ring = CGRect(x: 344 * unit, y: 344 * unit, width: 336 * unit, height: 336 * unit)
            context.fill(Path(ellipseIn: ring), with: .color(dark ? .white : Color(lineHex: 0x111111)))
            context.fill(Path(ellipseIn: ring.insetBy(dx: 56 * unit, dy: 56 * unit)), with: .color(dark ? Color(lineHex: 0x0B0B0D) : .white))
        }
        .frame(width: size, height: size)
        .background(dark ? Color(lineHex: 0x0B0B0D) : Color(lineHex: 0xF7F7F9))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: size * 0.225, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
        .accessibilityHidden(true)
    }
}
