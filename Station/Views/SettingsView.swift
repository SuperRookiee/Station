import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var editingCommute: Commute.Kind?

    var body: some View {
        @Bindable var settings = model.settings
        List {
            Group {
            Section {
                CardRows {
                    ForEach(Commute.Kind.allCases, id: \.self) { kind in
                        let commute = model.commute(kind)
                        Button {
                            editingCommute = kind
                        } label: {
                            HStack {
                                SettingLabel(icon: kind.icon, color: kind == .work ? Theme.blockArrival : Theme.blockDone,
                                             title: "\(kind.title) 경로", subtitle: commute.map(Self.summary) ?? "아직 등록하지 않았습니다")
                                Spacer(minLength: 8)
                                Text(commute == nil ? "등록" : "편집")
                                    .fontWeight(.medium)
                                    .foregroundStyle(Theme.tint)
                            }
                        }
                        .foregroundStyle(Theme.ink)
                        .swipeActions(edge: .trailing) {
                            if commute != nil {
                                Button("지우기", systemImage: "trash", role: .destructive) { model.deleteCommute(kind) }
                            }
                        }
                    }
                }
            } header: {
                Text("출퇴근").eyebrow()
            } footer: {
                Text("홈의 출근·퇴근 단추와 단축어가 이 경로로 안내를 시작합니다. 왼쪽으로 밀면 지울 수 있습니다.").note()
            }

            Section {
                CardRows {
                    if model.notificationsDenied {
                        Button {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        } label: {
                            SettingLabel(icon: "bell.slash.fill", color: Theme.blockAlert, title: "알림이 꺼져 있습니다",
                                         subtitle: "눌러서 켜 주세요. 꺼져 있으면 하차 알림이 울리지 않습니다.")
                        }
                    }
                    Toggle(isOn: $settings.stationAlerts) {
                        SettingLabel(icon: "bell.badge.fill", color: Theme.blockExtra, title: "1정거장마다 알림 받기")
                    }
                    Stepper(value: $settings.alightStopsBefore, in: 1...3) {
                        SettingLabel(icon: "figure.walk.departure", color: Theme.blockAlert, title: "하차·환승 알림",
                                     subtitle: "\(settings.alightStopsBefore)정거장 전에 알립니다")
                    }
                    Toggle(isOn: $settings.voiceGuide) {
                        SettingLabel(icon: "speaker.wave.2.fill", color: Theme.blockArrival, title: "음성으로 읽기", subtitle: "하차·환승 알림을 소리 내어 읽습니다")
                    }
                    if settings.voiceGuide {
                        Toggle(isOn: $settings.voiceInSilent) {
                            SettingLabel(icon: "bell.slash.fill", color: Theme.blockNotice, title: "무음 모드에서도 읽기",
                                         subtitle: settings.voiceInSilent ? "무음 모드여도, 화면을 잠가도 읽습니다" : "무음 모드에서는 읽지 않고, 앱이 떠 있을 때만 읽습니다")
                        }
                    }
                    Toggle(isOn: $settings.keepAwake) {
                        SettingLabel(icon: "sun.max.fill", color: Theme.blockNotice, title: "안내 중 화면 켜 두기")
                    }
                    Toggle(isOn: $settings.liveActivity) {
                        SettingLabel(icon: "lock.iphone", color: Theme.blockDone, title: "잠금 화면에 표시", subtitle: "다이내믹 아일랜드에도 함께 나옵니다")
                    }
                }
            } header: {
                Text("알림").eyebrow()
            } footer: {
                Text("앱이 화면에 떠 있는 동안에만 실제 열차 위치를 확인합니다. 앱을 내려 두거나 화면이 꺼지면 예상 시각 기준의 알림만 울리고, 잠금 화면 표시도 예상 시각 기준으로 남은 시간만 줄어듭니다. ‘무음 모드에서도 읽기’를 켜 두면 안내 중에는 앱을 내려 두거나 화면을 잠가도 열차 위치를 계속 확인하고 소리 내어 읽습니다. 무음 모드여도 소리가 나므로 이어폰을 쓸 때 켜는 것을 권합니다. 배터리를 조금 더 쓰고, 간편 알림에서는 예상 시각 알림만 울립니다.").note()
            }

            Section {
                CardRows {
                    Toggle(isOn: $settings.autoDeparture) {
                        SettingLabel(icon: "location.fill", color: Theme.blockDone, title: "가까운 역을 출발역으로", subtitle: "앱을 열 때 현재 위치로 정합니다")
                    }
                }
            } header: {
                Text("출발역").eyebrow()
            } footer: {
                Text("위치 접근을 허용한 경우에만 동작합니다. 위치는 기기 안에서 가까운 역을 찾는 데만 쓰고 저장하거나 전송하지 않습니다.").note()
            }

            Section {
                CardRows {
                    Picker(selection: $settings.appearance) {
                        Text("시스템 설정").tag("system")
                        Text("라이트").tag("light")
                        Text("다크").tag("dark")
                    } label: {
                        SettingLabel(icon: "circle.lefthalf.filled", color: Theme.blockArrival, title: "화면 모드")
                    }
                    NavigationLink(value: Screen.themes) {
                        HStack(spacing: 8) {
                            SettingLabel(icon: "paintpalette.fill", color: Theme.blockExtra, title: "테마")
                            Spacer(minLength: 8)
                            Text(settings.theme.spec.name)
                                .foregroundStyle(Theme.ink)
                        }
                    }
                }
            } header: {
                Text("화면").eyebrow()
            }

            Section {
                CardRows {
                    // 단축어 앱의 보관함에는 이 앱의 단축어가 따로 보이지 않는다. 그래서 여는 단추 하나만 두지 않고 쓰는 길을 적는다.
                    SettingLabel(icon: "mic.fill", color: Theme.blockArrival, title: "Siri에게 말하기",
                                 subtitle: "“스테이션 출근 안내 시작”, “스테이션에서 강남 가기”")
                    SettingLabel(icon: "magnifyingglass", color: Theme.blockNotice, title: "검색에서 바로 실행",
                                 subtitle: "홈 화면 검색에 ‘스테이션’을 입력하면 출근·퇴근과 역 단추가 나옵니다")
                    Button {
                        if let url = URL(string: "shortcuts://") { openURL(url) }
                    } label: {
                        HStack {
                            SettingLabel(icon: "square.stack.3d.up.fill", color: Theme.blockExtra, title: "단축어에 넣기",
                                         subtitle: "단축어 앱에서 ＋를 누르고 동작 검색에 ‘스테이션’을 입력합니다")
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.forward")
                                .font(Theme.font(.footnote).weight(.medium))
                                .foregroundStyle(Theme.ink)
                        }
                    }
                    .foregroundStyle(Theme.ink)
                    .accessibilityHint("단축어 앱을 엽니다")
                }
            } header: {
                Text("Siri와 단축어").eyebrow()
            } footer: {
                Text("어느 쪽으로 실행해도 앱이 열리며 안내를 시작합니다. 역 이름은 즐겨찾기와 최근에 간 역만 나옵니다. 출근·퇴근은 위의 출퇴근에서 경로를 먼저 등록해야 합니다.").note()
            }

            Section {
                CardRows {
                    NavigationLink(value: Screen.apiKey) {
                        HStack {
                            SettingLabel(icon: "key.fill", color: Theme.blockDone, title: "개인 API 키 입력")
                            Spacer(minLength: 8)
                            Text(settings.keyLooksWrong ? "확인 필요" : settings.hasOwnKey ? "사용 중" : "없음")
                                .fontWeight(Theme.detailWeight)
                                .foregroundStyle(Theme.ink)
                        }
                    }
                    LabeledContent("버전") {
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                            .font(Theme.font(.body).monospacedDigit().weight(Theme.detailWeight))
                            .foregroundStyle(Theme.ink)
                    }
                }
            } header: {
                Text("정보").eyebrow()
            } footer: {
                Text("열차 운행 정보는 서울특별시 공공데이터(서울 열린데이터광장)를 사용하며, 실제 운행과 차이가 날 수 있습니다. 역 위치는 © OpenStreetMap contributors, 빠른 환승 위치와 역 사이 운행 시간은 서울교통공사(공공데이터포털·서울 열린데이터광장) 자료를, 코레일 구간의 운행 시간과 급행 정차역은 한국철도공사 시각표를 썼습니다. 이 앱은 위치 정보를 포함해 어떤 개인 정보도 수집하거나 외부로 보내지 않습니다.").note()
            }
            }
        }
        .toggleStyle(SwitchToggleStyle(tint: Theme.success))
        .cardList()
        .navigationTitle("설정")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refreshNotificationStatus() }
        .sheet(item: $editingCommute) { kind in
            CommuteEditView(kind: kind)
                .preferredColorScheme(model.settings.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshNotificationStatus() } }
        }
    }

    /// 등록한 경로를 한 줄로: 어디서 어디로, 거치는 역, 알림 시각.
    static func summary(_ commute: Commute) -> String {
        var text = "\(commute.from) → \(commute.to)"
        if let via = commute.via { text += " · \(via) 경유" }
        if commute.alarm { text += " · \(String(format: "%02d:%02d", commute.hour, commute.minute)) 알림" }
        return text
    }
}
