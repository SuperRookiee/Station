import SwiftUI

/// 역이 속한 노선 색을 차례로 나눠 칠한 띠. 환승역은 노선 수만큼 색이 나뉜다.
struct LineStripe: View {
    let lines: [SubwayLine]
    var axis: Axis = .vertical

    var body: some View {
        let colors = lines.isEmpty ? [Color.gray] : lines.map(\.color)
        Group {
            if axis == .vertical {
                VStack(spacing: 0) { ForEach(Array(colors.enumerated()), id: \.offset) { $0.element } }
            } else {
                HStack(spacing: 0) { ForEach(Array(colors.enumerated()), id: \.offset) { $0.element } }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 노선 색이 왼쪽 띠와 옅은 바탕으로 들어간 카드 바탕.
struct StationCardBackground: View {
    let lines: [SubwayLine]
    /// 바탕에 노선 색을 얼마나 진하게 깔지 (0이면 띠만)
    var tint: Double = 0.16
    var cornerRadius: CGFloat = 16

    var body: some View {
        let color = lines.first?.color ?? .gray
        ZStack(alignment: .leading) {
            Color(.secondarySystemGroupedBackground)
            LinearGradient(colors: [color.opacity(tint), color.opacity(tint * 0.2)], startPoint: .leading, endPoint: .trailing)
            LineStripe(lines: lines).frame(width: 6)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// 역 하나를 보여 주는 카드. 왼쪽 띠와 바탕에 그 역의 노선 색이 들어간다.
struct StationCard: View {
    let name: String
    /// 역 이름 앞에 붙일 작은 아이콘 (최근 기록 등)
    var icon: String?
    var showsChevron = true

    var body: some View {
        let lines = StationDirectory.lines(of: name)
        HStack(spacing: 10) {
            // 노선이 많은 환승역은 이름 옆에 다 들어가지 않으므로 아래 줄로 내린다.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    title
                    Spacer(minLength: 8)
                    badges(lines)
                }
                VStack(alignment: .leading, spacing: 6) {
                    title
                    badges(lines)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.vertical, 13)
        .frame(minHeight: 54)
        .background(StationCardBackground(lines: lines))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(lines.map(\.name).joined(separator: ", "))")
    }

    private var title: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(name)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }

    private func badges(_ lines: [SubwayLine]) -> some View {
        HStack(spacing: 4) {
            ForEach(lines) { LineBadge(line: $0) }
        }
    }
}

/// 옆으로 늘어놓는 작은 역 카드. 자주 가는 도착역에 쓴다.
struct StationTile: View {
    let name: String

    var body: some View {
        let lines = StationDirectory.lines(of: name)
        VStack(alignment: .leading, spacing: 8) {
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            HStack(spacing: 3) {
                ForEach(lines.prefix(3)) { LineBadge(line: $0, compact: true) }
                if lines.count > 3 {
                    Text("+\(lines.count - 3)")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 16)
        .padding(.bottom, 11)
        .frame(minWidth: 96, alignment: .leading)
        .background {
            ZStack(alignment: .top) {
                Color(.secondarySystemGroupedBackground)
                (lines.first?.color ?? .gray).opacity(0.14)
                LineStripe(lines: lines, axis: .horizontal).frame(height: 6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(lines.map(\.name).joined(separator: ", "))")
    }
}
