import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingKey = false
    @State private var keyCheck: KeyCheck = .idle

    private enum KeyCheck: Equatable {
        case idle, running
        case ok(Int)
        case failed(String)
    }

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Group {
            Section {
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
                Toggle(isOn: $settings.keepAwake) {
                    SettingLabel(icon: "sun.max.fill", color: Theme.blockNotice, title: "안내 중 화면 켜 두기")
                }
                Toggle(isOn: $settings.liveActivity) {
                    SettingLabel(icon: "lock.iphone", color: Theme.blockDone, title: "잠금 화면에 표시", subtitle: "다이내믹 아일랜드에도 함께 나옵니다")
                }
            } header: {
                Text("알림").eyebrow()
            } footer: {
                Text("앱이 화면에 떠 있는 동안에만 실제 열차 위치를 확인합니다. 앱을 내려 두거나 화면이 꺼지면 예상 시각 기준의 알림만 울리고, 잠금 화면 표시도 예상 시각 기준으로 남은 시간만 줄어듭니다. 음성 읽기는 무음 모드에서도 소리가 나므로 이어폰을 쓸 때 켜는 것을 권합니다.").note()
            }

            Section {
                Toggle(isOn: $settings.autoDeparture) {
                    SettingLabel(icon: "location.fill", color: Theme.blockDone, title: "가까운 역을 출발역으로", subtitle: "앱을 열 때 현재 위치로 정합니다")
                }
            } header: {
                Text("출발역").eyebrow()
            } footer: {
                Text("위치 접근을 허용한 경우에만 동작합니다. 위치는 기기 안에서 가까운 역을 찾는 데만 쓰고 저장하거나 전송하지 않습니다.").note()
            }

            Section {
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
            } header: {
                Text("화면").eyebrow()
            }

            Section {
                SettingLabel(icon: "key.fill", color: Theme.blockDone, title: "실시간 지하철 인증키",
                             subtitle: settings.hasOwnKey ? "직접 넣은 키를 쓰는 중" : settings.usesBuiltInKey ? "빌드에 넣은 키를 쓰는 중" : "공개 샘플 키를 쓰는 중")
                HStack {
                    Group {
                        if showingKey {
                            TextField("인증키 붙여 넣기", text: $settings.apiKey)
                        } else {
                            SecureField("인증키 붙여 넣기", text: $settings.apiKey)
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.password)
                    .font(settings.apiKey.isEmpty ? .body : .body.monospaced())
                    Button {
                        showingKey.toggle()
                    } label: {
                        Image(systemName: showingKey ? "eye.slash" : "eye")
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Theme.ink)
                    .accessibilityLabel(showingKey ? "인증키 가리기" : "인증키 보기")
                }
                if settings.keyLooksWrong {
                    Label("인증키는 영문과 숫자로만 되어 있습니다. 다시 확인해 주세요.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                if !settings.usesSampleKey && !settings.keyLooksWrong {
                    Button {
                        Task { await checkKey() }
                    } label: {
                        HStack(spacing: 8) {
                            switch keyCheck {
                            case .idle: Text("인증키 확인").fontWeight(.medium)
                            case .running:
                                ProgressView().controlSize(.small)
                                Text("확인하는 중")
                            case .ok(let n): Label("정상 · 열차 \(n)대 수신", systemImage: "checkmark.circle.fill")
                            case .failed: Label("확인 실패 · 다시 시도", systemImage: "xmark.circle.fill")
                            }
                        }
                    }
                    .tint(keyCheckColor)
                    .disabled(keyCheck == .running)
                    if case .failed(let message) = keyCheck {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                if let url = URL(string: "https://data.seoul.go.kr/") {
                    Link(destination: url) {
                        HStack {
                            Text("키 발급받기")
                                .fontWeight(.medium)
                            Spacer()
                            Text("서울 열린데이터광장")
                                .fontWeight(Theme.detailWeight)
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.medium))
                        }
                    }
                }
            } header: {
                Text("데이터").eyebrow()
            } footer: {
                Text((settings.usesBuiltInKey ? "지금은 빌드할 때 넣은 인증키를 쓰고 있습니다. 여기에 다른 키를 넣으면 그 키를 씁니다. " : "‘실시간 지하철 인증키’를 발급받아 넣으세요. 비워 두면 공개 샘플 키를 써서 노선당 열차가 5대까지만 보입니다. ") + "여기에 넣은 키는 이 기기의 키체인에만 저장되며, 서울시 서버가 암호화 연결(HTTPS)을 지원하지 않아 조회할 때는 암호화 없이 전송됩니다. 공용 와이파이에서는 유의해 주세요.").note()
            }

            Section {
                Button {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                } label: {
                    HStack {
                        SettingLabel(icon: "mic.fill", color: Theme.blockArrival, title: "단축어 앱 열기")
                        Spacer()
                        Image(systemName: "arrow.up.forward")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.ink)
                    }
                }
                .foregroundStyle(Theme.ink)
            } header: {
                Text("Siri와 단축어").eyebrow()
            } footer: {
                Text("“스테이션 출근 안내 시작”, “스테이션에서 강남 가기”처럼 말하면 앱이 열리며 안내를 시작합니다. 역 이름은 즐겨찾기와 최근에 간 역만 알아듣습니다. 단축어 앱에서 자동화에 넣을 수도 있습니다.").note()
            }

            Section {
                LabeledContent("버전") {
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                        .font(.body.monospacedDigit().weight(Theme.detailWeight))
                        .foregroundStyle(Theme.ink)
                }
            } header: {
                Text("정보").eyebrow()
            } footer: {
                Text("열차 운행 정보는 서울특별시 공공데이터(서울 열린데이터광장)를 사용하며, 실제 운행과 차이가 날 수 있습니다. 역 위치는 © OpenStreetMap contributors, 빠른 환승 위치와 역 사이 운행 시간은 서울교통공사(공공데이터포털·서울 열린데이터광장) 자료를, 코레일 구간의 운행 시간과 급행 정차역은 한국철도공사 시각표를 썼습니다. 이 앱은 위치 정보를 포함해 어떤 개인 정보도 수집하거나 외부로 보내지 않습니다.").note()
            }
            }
            .listRowBackground(Theme.row)
            .listRowSeparatorTint(Theme.hairline)
        }
        .toggleStyle(SwitchToggleStyle(tint: Theme.success))
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle("설정")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refreshNotificationStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshNotificationStatus() } }
        }
        .onChange(of: settings.apiKey) { keyCheck = .idle }
        .onDisappear { showingKey = false }
    }

    private var keyCheckColor: Color {
        switch keyCheck {
        case .ok: Theme.success
        case .failed: .red
        default: Theme.ink
        }
    }

    /// 지금 쓰는 키로 2호선을 한 번 조회해 본다.
    private func checkKey() async {
        guard let line = SubwayLine.all.first(where: { $0.name == "2호선" }) else { return }
        keyCheck = .running
        do {
            let trains = try await SeoulTrainService(key: model.settings.effectiveKey).trains(on: line)
            keyCheck = .ok(trains.count)
        } catch {
            keyCheck = .failed(error.localizedDescription)
        }
    }
}
