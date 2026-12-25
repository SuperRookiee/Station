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

// MARK: - 목록 안의 카드

/// 목록의 한 묶음(Section)에 든 줄들을 옅은 그림자가 깔린 카드 한 장으로 그린다.
///
/// 시스템의 묶음 목록(insetGrouped)은 칸 밖으로 나가는 것을 모두 잘라 내서 그림자를 둘 수 없다.
/// 그래서 목록은 `cardList()`로 두고, 줄마다 카드의 한 토막(`CardSlice`)을 바탕으로 그린다.
/// 줄에 `listRowBackground`를 따로 주면 그쪽이 이기므로 이 안의 줄에는 주지 않는다.
struct CardRows<Content: View>: View {
    var color: Color = Theme.row
    /// 줄 사이에 긋는 선의 색
    var rule: Color = Theme.hairline
    /// 어두운 화면에서 카드 둘레에 가는 선을 두를지. 늘 밝은 색 판에는 두르지 않는다.
    var outlined = true
    /// 줄 안쪽의 여백. 줄에 `listRowInsets`를 직접 주면 iOS 17에서는 먹지 않으므로 여기로 넘긴다.
    var insets: EdgeInsets?
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 18.0, *) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    slice(row, top: row.id == rows.first?.id, bottom: row.id == rows.last?.id)
                }
            }
        } else {
            // 내용물을 줄 단위로 나눠 받는 공개된 길이 iOS 18부터 있어서, 그 전에는 같은 일을 하는 밑바탕 타입을 쓴다.
            _VariadicView.Tree(Rows(slice: slice)) { content }
        }
    }

    private func slice(_ row: some View, top: Bool, bottom: Bool) -> some View {
        row
            .listRowBackground(CardSlice(color: color, top: top, bottom: bottom, outlined: outlined))
            .listRowInsets(insets)
            // 카드의 위아래 끝에는 선을 긋지 않고, 줄 사이의 선은 글이 끝나는 자리에서 멈춘다.
            .listRowSeparator(top ? .hidden : .automatic, edges: .top)
            .listRowSeparator(bottom ? .hidden : .automatic, edges: .bottom)
            .listRowSeparatorTint(rule)
            // 글이 짧은 줄에서도 선이 같은 자리에서 끝나도록 줄의 폭을 다 채운 뒤에 끝을 잡는다.
            .frame(maxWidth: .infinity, alignment: .leading)
            .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
    }

    private struct Rows<Slice: View>: _VariadicView_MultiViewRoot {
        let slice: (_VariadicView.Children.Element, Bool, Bool) -> Slice

        func body(children: _VariadicView.Children) -> some View {
            ForEach(children) { child in
                slice(child, child.id == children.first?.id, child.id == children.last?.id)
            }
        }
    }
}

/// 카드의 한 토막: 목록의 줄 하나가 차지하는 만큼의 카드 바탕.
/// 맨 위와 맨 아래 줄만 모서리를 둥글린다.
struct CardSlice: View {
    let color: Color
    let top: Bool
    let bottom: Bool
    var outlined = true
    @Environment(\.colorScheme) private var scheme

    /// 화면 가장자리에서 카드까지
    static let margin: CGFloat = 16
    /// 카드 가장자리에서 그 안의 글까지
    static let padding: CGFloat = 20
    /// 목록의 줄보다 카드가 양옆으로 더 나가는 폭. 시스템은 줄의 가장자리에서 16만큼 들여 글을 놓는다.
    static let overhang: CGFloat = padding - 16

    /// 그림자를 이으려고 이웃한 줄 쪽으로 모양을 늘리는 길이. 그림자가 번지는 폭보다 넉넉해야 한다.
    private static let reach: CGFloat = 24

    var body: some View {
        let radius = Theme.radiusLarge
        let shape = UnevenRoundedRectangle(topLeadingRadius: top ? radius : 0, bottomLeadingRadius: bottom ? radius : 0,
                                           bottomTrailingRadius: bottom ? radius : 0, topTrailingRadius: top ? radius : 0, style: .continuous)
        shape.fill(color)
            .background {
                // 줄마다 따로 그림자를 내면 줄 사이에서 끊기고 이웃한 줄 위로 번진다.
                // 이웃한 줄 쪽으로는 모양을 줄 밖까지 늘려 그림자를 낸 뒤 줄의 경계에서 잘라, 카드 한 장의 그림자처럼 잇는다.
                stretched(shape.fill(color))
                    .cardShadow()
                    .clipShape(SliceBounds(top: top, bottom: bottom, reach: Self.reach))
            }
            .overlay {
                if outlined && scheme == .dark {
                    stretched(shape.strokeBorder(Theme.hairline, lineWidth: 1))
                        .clipped()
                }
            }
            .padding(.horizontal, -Self.overhang)
    }

    /// 이웃한 줄 쪽으로 늘린다. 늘어난 만큼은 제 자리 밖으로 넘쳐 그려지고, 차지하는 자리는 줄 그대로다.
    private func stretched(_ view: some View) -> some View {
        view
            .padding(.top, top ? 0 : -Self.reach)
            .padding(.bottom, bottom ? 0 : -Self.reach)
    }
}

/// 카드 토막에서 그림자를 남길 범위: 카드의 바깥쪽으로는 넉넉히 두고, 이웃한 줄과 맞닿은 쪽은 줄의 경계까지만.
private struct SliceBounds: Shape {
    let top: Bool
    let bottom: Bool
    let reach: CGFloat

    func path(in rect: CGRect) -> Path {
        let minY = top ? rect.minY - reach : rect.minY
        let maxY = bottom ? rect.maxY + reach : rect.maxY
        return Path(CGRect(x: rect.minX - reach, y: minY, width: rect.width + reach * 2, height: maxY - minY))
    }
}

extension View {
    /// 카드로 나눈 목록의 모양. 줄은 `CardRows`가 카드로 그리고, 목록은 바탕만 깐다.
    func cardList() -> some View {
        listStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .contentMargins(.horizontal, CardSlice.margin + CardSlice.overhang, for: .scrollContent)
    }

    /// 구역 제목 줄의 오른쪽 끝을 카드의 가장자리까지 내민다.
    /// 제목은 카드 안의 글과 줄을 맞추지만, 끝에 두는 알약 단추는 제 여백이 있어 카드의 끝에 붙여야 가지런하다.
    func pillAtCardEdge() -> some View {
        padding(.trailing, -CardSlice.padding)
    }
}
