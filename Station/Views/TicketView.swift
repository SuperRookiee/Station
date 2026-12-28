import SwiftUI

extension RouteOption {
    /// 화면에 적는 소요 시간(분). 1분보다 짧게 적지 않는다.
    var minutes: Int { max(1, Int((seconds / 60).rounded())) }
    var transferText: String { transfers == 0 ? "환승 없음" : "환승 \(transfers)회" }
}

/// 홈 맨 위의 승차권: 지금 탈 만한 즐겨찾기 경로 하나를 크게 보여 준다. 이 화면의 색 판이다.
///
/// 항공권의 문법을 빌렸다. 출발과 도착을 양 끝에 같은 크기로 적고, 그 사이에 소요 시간과 환승을 놓고,
/// 역 이름 아래에는 떠나는 때와 닿는 때를 적는다. 점선 아래의 떼어 내는 쪽에는 출발 버튼을 둔다.
/// 시각은 역 사이 운행 시간으로 어림한 것이라 조회 횟수를 쓰지 않는다.
struct TicketView: View {
    let route: FavoriteRoute
    /// 이 길로 떠나면 고르게 될 경로. 찾지 못했으면 nil.
    let option: RouteOption?
    let now: Date
    let start: () -> Void
    let edit: () -> Void
    @Environment(\.colorScheme) private var scheme

    /// 점선 양 끝을 파낸 반원의 반지름
    private static let notch: CGFloat = 9

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                header
                ViewThatFits(in: .horizontal) {
                    wide
                    // 역 이름이 길거나 글씨를 키워 나란히 놓을 수 없으면 위아래로 쌓는다.
                    tall
                }
            }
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
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)

            HStack(spacing: 10) {
                Button(action: start) {
                    Text("이 길로 출발").frame(maxWidth: .infinity)
                }
                .buttonStyle(TicketButtonStyle())
                .disabled(option == nil)
                .accessibilityHint("이 경로로 안내를 시작합니다")
                Button(action: edit) {
                    Image(systemName: "pencil")
                }
                .buttonStyle(CircleIconButtonStyle(size: 44, onBlock: true))
                .accessibilityLabel("이 경로 편집")
            }
            .padding(.horizontal, CardSlice.padding)
            .padding(.vertical, 16)
            .background { piece(notchOnTop: true) }
        }
        .onBlock()
        // 두 조각이 승차권 한 장으로 그림자를 내게 묶는다.
        .compositingGroup()
        .cardShadow()
    }

    private func piece(notchOnTop: Bool) -> some View {
        let shape = TicketPiece(notchOnTop: notchOnTop, radius: Theme.radiusLarge, notch: Self.notch)
        return shape.fill(Theme.blockRoute)
            .overlay {
                // 색 판이 화면 모드를 따르는 테마는 어두운 화면에서 바탕과 붙어 보이므로 가는 선을 두른다.
                if Theme.spec.blocksFollowScheme && scheme == .dark {
                    shape.stroke(Theme.hairline, lineWidth: 1)
                }
            }
    }

    /// 항공권의 편명 줄에 해당한다: 타는 노선들과, 경유역·알림 시각.
    private var header: some View {
        HStack(spacing: 4) {
            ForEach(lines) { LineBadge(line: $0, compact: true) }
            Spacer(minLength: 8)
            if let detail = route.detail {
                Text(detail).eyebrow().lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    private var wide: some View {
        HStack(alignment: .center, spacing: 12) {
            endpoint(title: "출발", name: route.from, time: "지금", alignment: .leading)
            VStack(spacing: 6) {
                if let option {
                    Text("약 \(option.minutes)분").eyebrow().contentTransition(.numericText())
                    track
                    Text(option.transferText).eyebrow()
                } else {
                    track
                }
            }
            .frame(minWidth: 72)
            endpoint(title: "도착", name: route.to, time: arrival, alignment: .trailing)
        }
    }

    private var tall: some View {
        VStack(alignment: .leading, spacing: 12) {
            endpoint(title: "출발", name: route.from, time: "지금", alignment: .leading, scales: true)
            if let option {
                Text("약 \(option.minutes)분 · \(option.transferText)").eyebrow()
            }
            endpoint(title: "도착", name: route.to, time: arrival, alignment: .leading, scales: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 한쪽 끝: 이름표, 큰 역 이름, 그 아래 시각.
    private func endpoint(title: String, name: String, time: String?, alignment: HorizontalAlignment, scales: Bool = false) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(title).eyebrow()
            Text(name)
                .font(Theme.font(.title).weight(Theme.displayWeight))
                .tracking(-0.6)
                .lineLimit(1)
                .minimumScaleFactor(scales ? 0.6 : 1)
            if let time {
                Text(time)
                    .font(Theme.font(.subheadline).weight(.medium).monospacedDigit())
                    .contentTransition(.numericText())
            }
        }
        .foregroundStyle(Theme.onBlock)
        .fixedSize(horizontal: !scales, vertical: false)
    }

    /// 두 역을 잇는 길: 점선 가운데에 열차를 둔다.
    private var track: some View {
        HStack(spacing: 6) {
            dots
            Image(systemName: "tram.fill")
                .font(Theme.font(.footnote))
                .foregroundStyle(Theme.onBlock)
            dots
        }
        .accessibilityHidden(true)
    }

    private var dots: some View {
        TearLine()
            .stroke(Theme.onBlock, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 5]))
            .frame(height: 2)
    }

    private var lines: [SubwayLine] {
        var seen = Set<String>()
        return (option?.legs.map(\.line) ?? []).filter { seen.insert($0.name).inserted }
    }

    /// 지금 떠나면 닿는 시각. 열차를 기다리는 시간이 빠진 어림이라 "쯤"을 붙인다.
    private var arrival: String? {
        option.map { "\(now.addingTimeInterval($0.seconds).formatted(date: .omitted, time: .shortened))쯤" }
    }

    private var spoken: String {
        guard let option, let arrival else { return "\(route.from)에서 \(route.to), 경로를 찾지 못했습니다" }
        return "\(route.from)에서 \(route.to), 약 \(option.minutes)분, \(option.transferText), 지금 떠나면 \(arrival) 도착"
            + (route.detail.map { ", \($0)" } ?? "")
    }
}

/// 즐겨찾기 목록의 한 줄: 출발역과 도착역을 같은 굵기로 나란히 적고, 끝에 소요 시간을 둔다.
struct FavoriteRow: View {
    let route: FavoriteRoute
    let option: RouteOption?

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(route.from)
                    Image(systemName: "arrow.right")
                        .font(Theme.font(.footnote).weight(.semibold))
                        .accessibilityHidden(true)
                    Text(route.to)
                }
                .font(Theme.font(.body).weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                if let detail = route.detail {
                    Text(detail).finePrint().lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let option {
                Text("\(option.minutes)분")
                    .font(Theme.font(.subheadline).weight(.medium).monospacedDigit())
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(route.from)에서 \(route.to)" + (option.map { ", 약 \($0.minutes)분" } ?? "") + (route.detail.map { ", \($0)" } ?? ""))
    }
}

/// 승차권 위의 버튼. 색 판 위에서는 글씨 색 바탕의 알약이 어느 테마에서나 가장 또렷하다.
private struct TicketButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    /// 테마가 바뀌면 다시 그리도록 읽어 둔다.
    @Environment(\.themeStyle) private var themeStyle

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(.body).weight(.semibold))
            .foregroundStyle(Theme.blockRoute)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Theme.onBlock, in: Capsule())
            .pressFeedback(configuration.isPressed, wash: Theme.blockRoute, in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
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

    func path(in rect: CGRect) -> Path {
        let r = min(radius, rect.height / 2, rect.width / 2)
        // 홈이 아래에 있는 모양으로 그린 뒤, 위에 있어야 하면 뒤집는다.
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + r), radius: r)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - notch))
        path.addArc(center: CGPoint(x: rect.maxX, y: rect.maxY), radius: notch, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX + notch, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX, y: rect.maxY), radius: notch, startAngle: .degrees(0), endAngle: .degrees(270), clockwise: true)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + r, y: rect.minY), radius: r)
        path.closeSubpath()
        guard notchOnTop else { return path }
        return path.applying(CGAffineTransform(translationX: 0, y: rect.minY + rect.maxY).scaledBy(x: 1, y: -1))
    }
}
