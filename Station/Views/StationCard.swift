import SwiftUI

/// 역 하나를 보여 주는 카드. 노선은 색 배지로 보인다.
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
            if showsChevron { Chevron() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 54)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(lines.map(\.name).joined(separator: ", "))")
    }

    private var title: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            Text(name)
                .font(.body.weight(.medium))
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 3) {
                ForEach(lines.prefix(3)) { LineBadge(line: $0, compact: true) }
                if lines.count > 3 {
                    Text("+\(lines.count - 3)")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
            }
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(minWidth: 104, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(lines.map(\.name).joined(separator: ", "))")
    }
}
