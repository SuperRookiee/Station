import SwiftUI

/// 처음 실행했을 때 한 번 보여 주는 안내. 권한을 왜 쓰는지 알린 뒤에 테마와 글꼴을 고르고 자주 가는 경로를 넣게 한다.
/// 한 화면에 하나씩만 묻는다. 권한의 시스템 창은 한 번 거절하면 다시 띄울 수 없으므로, 이유를 먼저 읽고 답할 수 있게 한다.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var asking = false
    @State private var adding: FavoriteRoute?

    private let margin = CardSlice.margin + CardSlice.overhang

    var body: some View {
        let step = model.welcomeStep ?? .permissions
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header(step)
                content(step)
            }
            .padding(.horizontal, margin)
            .padding(.top, 40)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // 단계가 바뀌면 새 화면으로 보아 맨 위에서 다시 시작한다.
        .id(step)
        .transition(.opacity)
        .background(Theme.canvas)
        .safeAreaInset(edge: .bottom) { bar(step) }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: step)
        .sheet(item: $adding) { FavoriteEditView(route: $0) }
    }

    // MARK: - 제목

    private func header(_ step: WelcomeStep) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if step == .permissions { AppMark(size: 56) }
            Text("\(step.rawValue + 1) / \(WelcomeStep.allCases.count)")
                .eyebrow()
                .monospacedDigit()
                .accessibilityLabel("\(WelcomeStep.allCases.count)단계 가운데 \(step.rawValue + 1)단계")
            Text(title(step))
                .font(Theme.font(.title).weight(Theme.displayWeight))
                .accessibilityAddTraits(.isHeader)
            Text(summary(step))
                .font(Theme.font(.body))
        }
        .foregroundStyle(Theme.ink)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func title(_ step: WelcomeStep) -> String {
        switch step {
        case .permissions: "내릴 역을 놓치지 않게\n알려 드립니다"
        case .theme: "테마를 골라 주세요"
        case .font: "글꼴을 골라 주세요"
        case .favorite: "자주 가는 경로를\n넣어 두세요"
        }
    }

    private func summary(_ step: WelcomeStep) -> String {
        switch step {
        case .permissions: "시작하기 전에 두 가지 권한을 확인합니다."
        case .theme: "고르면 화면이 바로 바뀝니다. 설정에서 언제든지 바꿀 수 있습니다."
        case .font: "역 이름과 시각이 이 글꼴로 보입니다. 테마와 따로 고릅니다."
        case .favorite: "홈에 승차권으로 놓여, 한 번 눌러 안내를 시작할 수 있습니다."
        }
    }

    // MARK: - 내용

    @ViewBuilder
    private func content(_ step: WelcomeStep) -> some View {
        switch step {
        case .permissions:
            reasons {
                reason(icon: "bell.fill", color: Theme.blockExtra, title: "알림",
                       text: "내릴 역과 갈아탈 역이 가까워지면 알려 드립니다. 앱을 내려 두거나 화면을 잠가도 받을 수 있습니다.")
                rule
                reason(icon: "location.fill", color: Theme.blockDone, title: "위치",
                       text: "가까운 역을 출발역으로 잡고, 안내 중 잠금 화면의 열차 위치를 갱신하는 데 씁니다. 위치는 기기 안에서만 쓰고 저장하거나 보내지 않습니다.")
            }
            Text("허용하지 않아도 앱을 쓸 수 있고, 설정 앱에서 언제든지 바꿀 수 있습니다.").note()
        case .theme:
            ThemeChoices()
        case .font:
            FontChoices()
        case .favorite:
            if model.favorites.isEmpty {
                reasons {
                    reason(icon: "ticket.fill", color: Theme.blockRoute, title: "승차권 한 장",
                           text: "출발역과 도착역을 정해 두면 홈에서 눌러 바로 떠납니다.")
                    rule
                    reason(icon: "alarm.fill", color: Theme.blockAlert, title: "정해진 시각 알림",
                           text: "출근 시각처럼 늘 타는 때에 알림을 받고, 눌러서 안내를 시작합니다.")
                }
                Text("지금 넣지 않아도 홈에서 언제든지 넣을 수 있습니다.").note()
            } else {
                reasons {
                    ForEach(Array(model.favorites.enumerated()), id: \.element.id) { index, route in
                        if index > 0 { rule }
                        reason(icon: "ticket.fill", color: Theme.blockRoute, title: route.label,
                               text: [route.title, route.detail].compactMap { $0 }.joined(separator: " · "))
                    }
                }
                Button("경로 하나 더 넣기", systemImage: "plus") { adding = FavoriteRoute(from: "", to: "") }
                    .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
            }
        }
    }

    private func reasons(@ViewBuilder _ rows: () -> some View) -> some View {
        VStack(spacing: 0, content: rows)
            .padding(.horizontal, CardSlice.padding)
            .hairlineCard()
    }

    private var rule: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 42)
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

    // MARK: - 아래 버튼

    /// 단계마다 주된 버튼은 하나만 둔다. 되돌아가기와 건너뛰기는 그 옆에 작게 놓는다.
    private func bar(_ step: WelcomeStep) -> some View {
        HStack(spacing: 10) {
            if step.previous != nil {
                Button { model.backWelcome() } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(CircleIconButtonStyle(size: 44))
                    .accessibilityLabel("이전 단계")
            }
            switch step {
            case .permissions:
                // 안내를 읽은 뒤에는 시스템 창으로 넘어가는 길 하나만 둔다. 고르는 것은 시스템 창에서 한다.
                primary("계속") {
                    asking = true
                    Task {
                        await model.askWelcomePermissions()
                        asking = false
                    }
                }
                .disabled(asking)
            case .theme, .font:
                primary("다음") { model.advanceWelcome() }
            case .favorite:
                if model.favorites.isEmpty {
                    Button("건너뛰기") { model.advanceWelcome() }
                        .buttonStyle(PillButtonStyle(kind: .secondary))
                    primary("경로 넣기") { adding = FavoriteRoute(from: "", to: "") }
                } else {
                    primary("시작하기") { model.advanceWelcome() }
                }
            }
        }
        .padding(.horizontal, margin)
        .padding(.vertical, 12)
        .background(Theme.canvas)
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: .primary))
    }
}
