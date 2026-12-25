import SwiftUI

/// 색 바탕에 흰 아이콘을 넣은 둥근 네모. 시스템 설정의 아이콘과 같은 모양이다.
struct IconBubble: View {
    let systemName: String
    var color: Color = .accentColor
    var size: CGFloat = 29

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.52, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// 설정 목록의 한 줄에 쓰는 이름표: 아이콘, 제목, 작은 설명.
struct SettingLabel: View {
    let icon: String
    var color: Color = .accentColor
    let title: String
    var subtitle: String?

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(Color.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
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
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color(.tertiaryLabel))
            .accessibilityHidden(true)
    }
}
