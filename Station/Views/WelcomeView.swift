import SwiftUI

/// 처음 실행했을 때 한 번 보여 주는 화면. 어떤 권한을 왜 쓰는지 알린 뒤에 시스템의 허용 창을 띄운다.
/// 시스템 창은 한 번 거절하면 다시 띄울 수 없으므로, 이유를 먼저 읽고 답할 수 있게 한다.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var asking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    AppMark(size: 56)
                    Text("내릴 역을 놓치지 않게\n알려 드립니다")
                        .font(Theme.font(.title).weight(Theme.displayWeight))
                        .accessibilityAddTraits(.isHeader)
                    Text("시작하기 전에 두 가지 권한을 확인합니다.")
                        .font(Theme.font(.body))
                }
                .foregroundStyle(Theme.ink)

                VStack(spacing: 0) {
                    reason(icon: "bell.fill", color: Theme.blockExtra, title: "알림",
                           text: "내릴 역과 갈아탈 역이 가까워지면 알려 드립니다. 앱을 내려 두거나 화면을 잠가도 받을 수 있습니다.")
                    Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 62)
                    reason(icon: "location.fill", color: Theme.blockDone, title: "위치",
                           text: "가까운 역을 출발역으로 잡는 데만 씁니다. 위치는 기기 안에서만 쓰고 저장하거나 보내지 않습니다.")
                }
                .padding(.horizontal, CardSlice.padding)
                .hairlineCard()

                Text("허용하지 않아도 앱을 쓸 수 있고, 설정 앱에서 언제든지 바꿀 수 있습니다.").note()
            }
            .padding(.horizontal, CardSlice.margin + CardSlice.overhang)
            .padding(.top, 40)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.canvas)
        .safeAreaInset(edge: .bottom) {
            // 안내를 읽은 뒤에는 시스템 창으로 넘어가는 길 하나만 둔다. 고르는 것은 시스템 창에서 한다.
            Button {
                asking = true
                Task { await model.finishWelcome() }
            } label: {
                Text("계속")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(kind: .primary))
            .disabled(asking)
            .padding(.horizontal, CardSlice.margin + CardSlice.overhang)
            .padding(.vertical, 12)
            .background(Theme.canvas)
        }
    }

    private func reason(icon: String, color: Color, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconBubble(systemName: icon, color: color)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Theme.font(.body).weight(.semibold))
                Text(text)
                    .font(Theme.font(.footnote))
            }
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
        .accessibilityElement(children: .combine)
    }
}
