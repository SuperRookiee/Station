import SwiftUI

/// 파스텔 색 동그라미에 검은 아이콘을 넣은 것. 설정 목록의 줄마다 하나씩 붙는다.
struct IconBubble: View {
    let systemName: String
    var color: Color = Theme.lime
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.47, weight: .medium))
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(color, in: Circle())
            .accessibilityHidden(true)
    }
}

/// 설정 목록의 한 줄에 쓰는 이름표: 아이콘, 제목, 작은 설명.
struct SettingLabel: View {
    let icon: String
    var color: Color = Theme.lime
    let title: String
    var subtitle: String?

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.ink)
                }
            }
        } icon: {
            IconBubble(systemName: icon, color: color)
        }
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
