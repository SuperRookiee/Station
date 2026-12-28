import SwiftUI

extension RouteOption {
    /// 화면에 적는 소요 시간(분). 1분보다 짧게 적지 않는다.
    var minutes: Int { max(1, Int((seconds / 60).rounded())) }
    var transferText: String { transfers == 0 ? "환승 없음" : "환승 \(transfers)회" }
    /// 지나는 역의 수 (내리는 역까지)
    var stops: Int { legs.reduce(0) { $0 + $1.stops } }
    /// 갈아타는 역의 이름들. 갈아타지 않으면 "없음".
    var transferStations: String { legs.count > 1 ? legs.dropLast().map(\.destName).joined(separator: "·") : "없음" }
}

/// 승차권 안의 자리를 잴 때 기준으로 삼는 좌표 공간의 이름
let ticketSpace = "ticket"

/// 승차권에서 출발역의 큰 이름이 끝나는 높이. 겹쳐 둔 묶음이 장을 어디까지 내밀지 정하는 데 쓴다.
/// 테마마다 글꼴이 달라 이 높이가 달라지므로, 정해 둔 값 대신 그린 자리를 잰다.
struct TicketPeekKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// 승차권 둘레에 두르는 노선 색. 색을 고르게 나눠 놓되, 양 끝 모서리에서는 섞이지 않은 제 색이 보이게 안쪽으로 조금 들여 놓는다.
func ticketBorder(_ colors: [Color]) -> LinearGradient {
    let stops = colors.count > 1
        ? colors.enumerated().map { Gradient.Stop(color: $1, location: 0.15 + 0.7 * CGFloat($0) / CGFloat(colors.count - 1)) }
        : colors.map { Gradient.Stop(color: $0, location: 0) }
    return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
}

/// 승차권 모양의 색 판. 점선 위쪽(`top`)과 떼어 내는 쪽(`stub`)으로 나뉘고, 점선 양 끝은 반원으로 파여 있다.
/// 홈의 즐겨찾기와 안내 화면의 맨 위 카드가 같은 모양을 쓴다.
struct TicketCard<Top: View, Stub: View>: View {
    var color: Color = Theme.blockRoute
    /// 둘레에 두르는 색. 타는 노선의 색을 탄 순서대로 넣으면 왼쪽(출발)에서 오른쪽(도착)으로 이어진다. 비면 두르지 않는다.
    var border: [Color] = []
    @ViewBuilder var top: Top
    @ViewBuilder var stub: Stub
    @Environment(\.colorScheme) private var scheme

    /// 점선 양 끝을 파낸 반원의 반지름
    private static var notch: CGFloat { 9 }

    var body: some View {
        VStack(spacing: 0) {
            top
                .padding(.horizontal, CardSlice.padding)
                .padding(.top, 18)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { piece(notchOnTop: false) }
                .overlay(alignment: .bottom) {
                    TearLine()
                        .stroke(Theme.onBlock.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 6]))
                        .frame(height: 1.5)
                        .padding(.horizontal, Self.notch + 6)
                        .offset(y: 0.75)
                }
            stub
                .padding(.horizontal, CardSlice.padding)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { piece(notchOnTop: true) }
        }
        .coordinateSpace(name: ticketSpace)
        .onBlock()
        // 두 조각이 승차권 한 장으로 그림자를 내게 묶는다.
        .compositingGroup()
        .cardShadow()
    }

    private func piece(notchOnTop: Bool) -> some View {
        let shape = TicketPiece(notchOnTop: notchOnTop, radius: Theme.radiusLarge, notch: Self.notch)
        return shape.fill(color)
            .overlay {
                if !border.isEmpty {
                    // 승차권이 모두 같은 색이라 겹쳐 두면 가려내기 어려우므로, 타는 노선의 색을 둘레에 가늘게 두른다.
                    // 선을 두 배로 그은 뒤 모양대로 잘라 안쪽 절반만 남긴다. 두 조각이 맞닿는 점선 자리에는 긋지 않는다.
                    TicketPiece(notchOnTop: notchOnTop, radius: Theme.radiusLarge, notch: Self.notch, open: true)
                        .stroke(ticketBorder(border), lineWidth: 5)
                        .clipShape(shape)
                } else if Theme.spec.blocksFollowScheme && scheme == .dark {
                    // 색 판이 화면 모드를 따르는 테마는 어두운 화면에서 바탕과 붙어 보이므로 가는 선을 두른다.
                    shape.stroke(Theme.hairline, lineWidth: 1)
                }
            }
    }
}

/// 승차권의 가운데 줄. 항공권의 문법을 빌려, 출발과 도착을 양 끝에 같은 크기로 적고
/// 그 사이의 선로 위아래에 소요 시간과 환승을, 역 이름 아래에는 떠나는 때와 닿는 때를 적는다.
struct TicketEndpoints: View {
    let from: String
    let to: String
    /// 역 이름 아래에 적는 글 (시각 등)
    var fromNote: String?
    var toNote: String?
    /// 선로 위아래에 적는 글 (소요 시간과 환승)
    var above: String?
    var below: String?
    // 꺼내는 동안 역 이름과 열차의 위치가 바뀌지 않도록 보조 글의 자리만 남긴다.
    var summaryOnly = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // 열차는 두 역 이름 사이가 아니라 카드의 가운데에 둔다. 그래야 이름 길이가 다른 승차권을 겹치거나 넘겨도 열차가 같은 자리에 있다.
            TicketSpan {
                endpoint(title: "출발", name: from, note: fromNote, alignment: .leading, reports: true)
                    .layoutValue(key: TicketPart.self, value: .from)
                endpoint(title: "도착", name: to, note: toNote, alignment: .trailing)
                    .layoutValue(key: TicketPart.self, value: .to)
                if let above {
                    Text(above).eyebrow().contentTransition(.numericText()).opacity(summaryOnly ? 0 : 1)
                        .layoutValue(key: TicketPart.self, value: .above)
                }
                Image(systemName: "tram.fill")
                    .font(Theme.font(.footnote))
                    .foregroundStyle(Theme.onBlock)
                    .accessibilityHidden(true)
                    .layoutValue(key: TicketPart.self, value: .train)
                if let below {
                    Text(below).eyebrow().opacity(summaryOnly ? 0 : 1)
                        .layoutValue(key: TicketPart.self, value: .below)
                }
                dots.layoutValue(key: TicketPart.self, value: .leftDots)
                dots.layoutValue(key: TicketPart.self, value: .rightDots)
            }
            // 역 이름이 길거나 글씨를 키워 나란히 놓을 수 없으면 위아래로 쌓는다.
            VStack(alignment: .leading, spacing: 12) {
                endpoint(title: "출발", name: from, note: fromNote, alignment: .leading, scales: true, reports: true)
                if above != nil || below != nil {
                    Text([above, below].compactMap { $0 }.joined(separator: " · ")).eyebrow().opacity(summaryOnly ? 0 : 1)
                }
                endpoint(title: "도착", name: to, note: toNote, alignment: .leading, scales: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 한쪽 끝: 이름표, 큰 역 이름, 그 아래 시각.
    private func endpoint(title: String, name: String, note: String?, alignment: HorizontalAlignment, scales: Bool = false, reports: Bool = false) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(title).eyebrow()
            Text(name)
                .font(Theme.font(.title).weight(Theme.displayWeight))
                .tracking(-0.6)
                .lineLimit(1)
                .minimumScaleFactor(scales ? 0.6 : 1)
                .background {
                    if reports {
                        GeometryReader { proxy in
                            Color.clear.preference(key: TicketPeekKey.self, value: proxy.frame(in: .named(ticketSpace)).maxY)
                        }
                    }
                }
            if let note {
                Text(note)
                    .opacity(summaryOnly ? 0 : 1)
                    .font(Theme.font(.subheadline).weight(.medium).monospacedDigit())
                    .contentTransition(.numericText())
            }
        }
        .foregroundStyle(Theme.onBlock)
        .fixedSize(horizontal: !scales, vertical: false)
    }

    /// 역 이름과 열차를 잇는 점선
    private var dots: some View {
        TearLine()
            .stroke(Theme.onBlock, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 5]))
            .frame(height: 2)
    }
}

/// `TicketSpan`에 놓는 조각이 무엇인지
private enum TicketPart: LayoutValueKey {
    enum Part { case from, to, above, train, below, leftDots, rightDots, other }
    static let defaultValue = Part.other
}

/// 승차권의 가운데 줄을 놓는다: 두 역은 양 끝에, 열차는 가로 한가운데에, 점선은 역에서 열차까지.
/// 소요 시간과 환승은 열차 위아래에 둔다. 한쪽 역 이름이 절반을 넘으면 열차를 가운데에 둘 수 없으므로,
/// 바라는 너비를 그만큼 크게 알려 `ViewThatFits`가 위아래로 쌓는 모양을 고르게 한다.
private struct TicketSpan: Layout {
    /// 역과 점선 사이, 점선과 열차 사이의 틈
    private let gap: CGFloat = 12, inner: CGFloat = 6
    /// 점선이 점선으로 보이는 가장 짧은 길이
    private let shortest: CGFloat = 12
    /// 열차 위아래 글과의 간격
    private let spacing: CGFloat = 6

    private func part(_ part: TicketPart.Part, in subviews: Subviews) -> LayoutSubview? {
        subviews.first { $0[TicketPart.self] == part }
    }

    private func size(_ part: TicketPart.Part, in subviews: Subviews) -> CGSize {
        self.part(part, in: subviews)?.sizeThatFits(.unspecified) ?? .zero
    }

    /// 열차와 그 위아래 글을 쌓은 높이, 그리고 그 안에서 열차의 가운데까지의 거리
    private func column(_ subviews: Subviews) -> (height: CGFloat, train: CGFloat) {
        let above = size(.above, in: subviews).height, below = size(.below, in: subviews).height
        let train = size(.train, in: subviews).height
        let top = above > 0 ? above + spacing : 0
        return (top + train + (below > 0 ? spacing + below : 0), top + train / 2)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let from = size(.from, in: subviews), to = size(.to, in: subviews)
        let train = size(.train, in: subviews).width
        let text = max(size(.above, in: subviews).width, size(.below, in: subviews).width, 72)
        // 열차가 가운데에 오려면 긴 쪽 역이 절반 안에 들어야 하고, 위아래 글은 두 역 사이에 들어야 한다.
        let ideal = max(2 * (max(from.width, to.width) + gap + shortest + inner) + train, from.width + to.width + 2 * gap + text)
        return CGSize(width: proposal.width ?? ideal, height: max(from.height, to.height, column(subviews).height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let from = size(.from, in: subviews), to = size(.to, in: subviews), train = size(.train, in: subviews)
        part(.from, in: subviews)?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        part(.to, in: subviews)?.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)

        let column = column(subviews)
        let top = bounds.midY - column.height / 2
        let line = top + column.train
        part(.above, in: subviews)?.place(at: CGPoint(x: bounds.midX, y: top), anchor: .top, proposal: .unspecified)
        part(.train, in: subviews)?.place(at: CGPoint(x: bounds.midX, y: line), anchor: .center, proposal: .unspecified)
        part(.below, in: subviews)?.place(at: CGPoint(x: bounds.midX, y: top + column.height), anchor: .bottom, proposal: .unspecified)

        let left = bounds.midX - train.width / 2 - inner, right = bounds.midX + train.width / 2 + inner
        let leftWidth = max(0, left - (bounds.minX + from.width + gap))
        let rightWidth = max(0, bounds.maxX - to.width - gap - right)
        part(.leftDots, in: subviews)?.place(at: CGPoint(x: left, y: line), anchor: .trailing, proposal: ProposedViewSize(width: leftWidth, height: 2))
        part(.rightDots, in: subviews)?.place(at: CGPoint(x: right, y: line), anchor: .leading, proposal: ProposedViewSize(width: rightWidth, height: 2))
    }
}

/// 홈의 승차권: 즐겨찾기 경로 하나. 이 화면의 색 판이다.
/// 항공권처럼 위쪽에는 출발과 도착을 크게 적고, 점선 아래의 떼어 내는 쪽에는 정차역 수와 환승역, 바코드를 둔다.
/// 겹쳐 두는 카드라 버튼을 올리지 않는다. 누르면 이 한 장만 남고, 출발 버튼과 자세한 내용은 그 아래에 나온다.
/// 시각은 역 사이 운행 시간으로 어림한 것이라 조회 횟수를 쓰지 않는다.
struct TicketView: View {
    let route: FavoriteRoute
    /// 이 경로로 떠나면 고르게 될 경로. 찾지 못했으면 nil.
    let option: RouteOption?
    let now: Date
    /// 홈 헤더에 적힌 지금 출발역에서 떠나는 경로인지. 그러면 딱지를 붙여, 헤더의 역과 승차권의 역이 같은 곳임을 알린다.
    var here = false
    var summaryOnly = false

    var body: some View {
        TicketCard(border: lines.map(\.badgeColor)) {
            VStack(alignment: .leading, spacing: 22) {
                // 항공권의 편명 줄에 해당한다: 타는 노선들과, 경유역·알림 시각.
                HStack(spacing: 4) {
                    ForEach(lines) { LineBadge(line: $0, compact: true) }
                    if here {
                        Text("여기서 출발")
                            .transition(.opacity)
                            .font(Theme.font(.caption2).weight(.semibold))
                            .foregroundStyle(Theme.onBlock)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Theme.onBlock.opacity(0.12), in: Capsule())
                            .padding(.leading, 2)
                            .fixedSize()
                    }
                    Spacer(minLength: 8)
                    if !summaryOnly, let detail = route.detail {
                        Text(detail).eyebrow().lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                TicketEndpoints(from: route.from, to: route.to, fromNote: "지금", toNote: arrival,
                                above: option.map { "약 \($0.minutes)분" }, below: option?.transferText, summaryOnly: summaryOnly)
            }
            .padding(.top, 6)
            .padding(.bottom, 4)
        } stub: {
            HStack(spacing: 12) {
                if let option {
                    TicketField(title: "정차", value: "\(option.stops)개 역")
                    TicketField(title: "환승역", value: option.transferStations)
                } else {
                    Text("경로를 찾지 못했습니다")
                        .font(Theme.font(.subheadline).weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                TicketBarcode(seed: route.id)
                    .frame(width: 58, height: 25)
                    .opacity(0.6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var lines: [SubwayLine] {
        var seen = Set<String>()
        return (option?.legs.map(\.line) ?? []).filter { seen.insert($0.name).inserted }
    }

    /// 지금 떠나면 닿는 시각. 열차를 기다리는 시간이 빠진 어림이지만, 소요 시간에 이미 "약"이 붙어 있어 여기에는 덧붙이지 않는다.
    private var arrival: String? {
        option.map { "\(now.addingTimeInterval($0.seconds).formatted(date: .omitted, time: .shortened))" }
    }

    private var spoken: String {
        guard let option, let arrival else { return "\(route.from)에서 \(route.to), 경로를 찾지 못했습니다" }
        return (here ? "여기서 출발, " : "") + "\(route.from)에서 \(route.to), 약 \(option.minutes)분, \(option.transferText), 지금 떠나면 \(arrival) 도착"
            + (route.detail.map { ", \($0)" } ?? "")
    }
}

/// 승차권에 적는 항목 하나: 작은 이름표와 그 아래 값. 항공권의 탑승구·좌석 칸처럼 나란히 놓는다.
struct TicketField: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).eyebrow()
            Text(value)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: value)
                .font(Theme.font(.headline).weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(Theme.onBlock)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 승차권 끝에 찍는 바코드 모양. 뜻이 있는 부호가 아니라, 승차권이라는 것을 한눈에 알리는 꾸밈이다.
/// 무늬는 `seed`로 정해서 승차권마다 다르고, 같은 승차권은 늘 같다.
struct TicketBarcode: View {
    let seed: String

    var body: some View {
        let widths = Barcode.widths(seed: seed).map { CGFloat($0) }
        return Canvas { context, size in
            let unit = size.width / widths.reduce(0, +)
            var x: CGFloat = 0
            for (index, width) in widths.enumerated() {
                if index.isMultiple(of: 2) {
                    context.fill(Path(CGRect(x: x, y: 0, width: width * unit, height: size.height)), with: .color(Theme.onBlock))
                }
                x += width * unit
            }
        }
        .accessibilityHidden(true)
    }
}

/// 가로로 긋는 선 하나. 점선으로 그어 떼어 내는 자리와 선로를 나타낸다.
private struct TearLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// 승차권의 위아래 조각. 서로 맞닿는 쪽의 두 모서리를 안으로 파내, 붙여 놓으면 양옆에 반원 홈이 생긴다.
/// 한 장으로 그리지 않고 둘로 나눈 것은, 내용의 높이를 재지 않고도 홈이 점선 자리에 오게 하려는 것이다.
private struct TicketPiece: Shape {
    let notchOnTop: Bool
    let radius: CGFloat
    let notch: CGFloat
    /// 다른 조각과 맞닿는 변을 긋지 않는다. 테두리를 그을 때 쓴다.
    var open = false

    func path(in rect: CGRect) -> Path {
        let r = min(radius, rect.height / 2, rect.width / 2)
        // 홈이 아래에 있는 모양으로 그린 뒤, 위에 있어야 하면 뒤집는다.
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + r), radius: r)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - notch))
        path.addArc(center: CGPoint(x: rect.maxX, y: rect.maxY), radius: notch, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
        if open {
            path.move(to: CGPoint(x: rect.minX + notch, y: rect.maxY))
        } else {
            path.addLine(to: CGPoint(x: rect.minX + notch, y: rect.maxY))
        }
        path.addArc(center: CGPoint(x: rect.minX, y: rect.maxY), radius: notch, startAngle: .degrees(0), endAngle: .degrees(270), clockwise: true)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + r, y: rect.minY), radius: r)
        if !open { path.closeSubpath() }
        guard notchOnTop else { return path }
        return path.applying(CGAffineTransform(translationX: 0, y: rect.minY + rect.maxY).scaledBy(x: 1, y: -1))
    }
}
