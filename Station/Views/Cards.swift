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
                        .font(.caption)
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
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.ink)
            .accessibilityHidden(true)
    }
}
