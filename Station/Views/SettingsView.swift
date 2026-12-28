import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var editingFavorite: FavoriteRoute?

    var body: some View {
        @Bindable var settings = model.settings
        List {
            Group {
            // 이 앱이 지금 어떻게 맞춰져 있는지를 한 장에 적은 승차권. 이 화면의 색 판이다.
            Section {
                pass
                    .padding(.horizontal, -CardSlice.overhang)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            Section {
                CardRows {
                    ForEach(model.favorites) { route in
                        Button {
                            editingFavorite = route
                        } label: {
                            HStack {
                                SettingLabel(icon: route.alarmSummary == nil ? "star.fill" : "alarm.fill", color: Theme.blockArrival,
                                             title: route.title, subtitle: route.detail)
                                Spacer(minLength: 8)
                                Text("편집")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                        .foregroundStyle(Theme.ink)
                        .swipeActions(edge: .trailing) {
                            Button("지우기", systemImage: "trash", role: .destructive) { model.deleteFavorite(route) }
                        }
                    }
                    Button {
                        editingFavorite = FavoriteRoute(from: "", to: "")
                    } label: {
                        SettingLabel(icon: "plus", color: Theme.blockDone, title: "경로 추가", subtitle: "정해진 시각에 알림도 걸 수 있습니다")
                    }
                    .foregroundStyle(Theme.ink)
                }
            } header: {
                Text("즐겨찾기 경로").eyebrow()
            } footer: {
                Text("홈의 즐겨찾기와 단축어가 이 경로로 안내를 시작합니다. 왼쪽으로 밀면 지울 수 있습니다.").note()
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
                        SettingLabel(icon: "bell.badge.fill", color: Theme.blockExtra, title: "매 정거장 알림", subtitle: "끄면 내릴 역이 가까워졌을 때부터만 알립니다")
                    }
                    Stepper(value: $settings.alightStopsBefore, in: 1...3) {
                        SettingLabel(icon: "figure.walk.departure", color: Theme.blockAlert, title: "하차·환승 알림",
                                     subtitle: "\(settings.alightStopsBefore)정거장 전부터 역마다 알립니다")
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
                    Toggle(isOn: $settings.backgroundTracking) {
                        SettingLabel(icon: "lock.open.fill", color: Theme.blockArrival, title: "화면을 잠가도 실시간 추적",
                                     subtitle: "앱을 내려 둬도 열차 위치를 계속 확인합니다")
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
                Text("‘화면을 잠가도 실시간 추적’을 켜 두면 안내 중에는 앱을 내려 두거나 화면을 잠가도 열차 위치를 계속 확인해 알림과 잠금 화면 표시를 실제 위치에 맞춥니다. 배터리를 조금 더 씁니다. 끄면 앱이 화면에 떠 있을 때만 확인하고, 그 밖에는 예상 시각 기준으로 알립니다. 앱을 완전히 종료하면 예상 시각 알림만 울립니다. 간편 알림은 언제나 예상 시각 기준입니다. ‘무음 모드에서도 읽기’는 무음 모드여도 소리가 나므로 이어폰을 쓸 때 켜는 것을 권합니다.").note()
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
                                 subtitle: "“스테이션에서 강남 가기”, “스테이션 강남 안내 시작”")
                    SettingLabel(icon: "magnifyingglass", color: Theme.blockNotice, title: "검색에서 바로 실행",
                                 subtitle: "홈 화면 검색에 ‘스테이션’을 입력하면 즐겨찾기 경로와 역 단추가 나옵니다")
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
                Text("어느 쪽으로 실행해도 앱이 열리며 안내를 시작합니다. 역 이름은 즐겨찾기 경로의 역과 최근에 간 역만 나옵니다. 즐겨찾기 경로는 단축어 앱에서 골라 넣을 수 있습니다.").note()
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
        .onChange(of: settings.backgroundTracking) { model.syncAwake() }
        .sheet(item: $editingFavorite) { route in
            FavoriteEditView(route: route)
                .preferredColorScheme(model.settings.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshNotificationStatus() } }
        }
    }

    /// 지금까지 이 앱으로 다닌 것을 한 장에 적은 승차권. 이 화면의 색 판이다.
    /// 홈과 안내 화면의 승차권과 같은 모양에, 경로 대신 지나온 역과 도착·환승 횟수를 적는다.
    /// 설정은 바로 아래 목록에서 보이므로 되풀이하지 않고, 열어 볼 때마다 조금씩 늘어나는 숫자를 둔다.
    private var pass: some View {
        let log = model.rideLog
        return TicketCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    AppMark(size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("탑승 기록").eyebrow()
                        Text("스테이션")
                            .font(Theme.font(.title2).weight(Theme.displayWeight))
                            .tracking(-0.4)
                    }
                    Spacer(minLength: 8)
                    if let since = log.since {
                        Text("\(since.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits)))부터").eyebrow()
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("지나온 역").eyebrow()
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(log.stations.formatted())
                            .font(Theme.font(.largeTitle).weight(.bold))
                            .tracking(-1)
                            .contentTransition(.numericText())
                        Text("역")
                            .font(Theme.font(.title3).weight(Theme.detailWeight))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("지나온 역 \(log.stations)역")
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                    GridRow {
                        TicketField(title: "도착", value: "\(log.trips.formatted())번")
                        TicketField(title: "환승", value: "\(log.transfers.formatted())번")
                        TicketField(title: "탄 시간", value: log.durationText)
                    }
                }
            }
        } stub: {
            HStack(spacing: 16) {
                TicketBarcode()
                    .frame(height: 34)
                Text(log.remark)
                    .font(Theme.font(.subheadline).weight(.semibold))
                    .fixedSize()
            }
        }
        .foregroundStyle(Theme.onBlock)
    }
}
