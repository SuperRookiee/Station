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
            Section {
                if model.notificationsDenied {
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: {
                        Label("알림이 꺼져 있습니다. 눌러서 켜 주세요.", systemImage: "bell.slash.fill")
                            .foregroundStyle(.orange)
                    }
                }
                Toggle("1정거장마다 알림 받기", isOn: $settings.stationAlerts)
                Stepper("하차·환승 \(settings.alightStopsBefore)정거장 전에 알림", value: $settings.alightStopsBefore, in: 1...3)
                Toggle("하차·환승 알림을 음성으로 읽기", isOn: $settings.voiceGuide)
                Toggle("안내 중 화면 켜 두기", isOn: $settings.keepAwake)
                Toggle("잠금 화면·다이내믹 아일랜드에 표시", isOn: $settings.liveActivity)
            } header: {
                Text("알림")
            } footer: {
                Text("앱이 화면에 떠 있는 동안에만 실제 열차 위치를 확인합니다. 앱을 내려 두거나 화면이 꺼지면 예상 시각 기준의 알림만 울리고, 잠금 화면 표시도 예상 시각 기준으로 남은 시간만 줄어듭니다. 음성 읽기는 무음 모드에서도 소리가 나므로 이어폰을 쓸 때 켜는 것을 권합니다.")
            }

            Section {
                Toggle("앱을 열 때 가까운 역을 출발역으로", isOn: $settings.autoDeparture)
            } header: {
                Text("출발역")
            } footer: {
                Text("위치 접근을 허용한 경우에만 동작합니다. 위치는 기기 안에서 가까운 역을 찾는 데만 쓰고 저장하거나 전송하지 않습니다.")
            }

            Section("화면") {
                Picker("화면 모드", selection: $settings.appearance) {
                    Text("시스템 설정").tag("system")
                    Text("라이트").tag("light")
                    Text("다크").tag("dark")
                }
                .pickerStyle(.segmented)
            }

            Section {
                HStack {
                    Group {
                        if showingKey {
                            TextField("실시간 지하철 인증키", text: $settings.apiKey)
                        } else {
                            SecureField("실시간 지하철 인증키", text: $settings.apiKey)
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.password)
                    .font(.body.monospaced())
                    Button {
                        showingKey.toggle()
                    } label: {
                        Image(systemName: showingKey ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.borderless)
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
                        HStack {
                            Text("인증키 확인")
                            Spacer()
                            switch keyCheck {
                            case .idle: EmptyView()
                            case .running: ProgressView()
                            case .ok(let n): Label("정상 (열차 \(n)대 수신)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                            }
                        }
                    }
                    .disabled(keyCheck == .running)
                    if case .failed(let message) = keyCheck {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                if let url = URL(string: "https://data.seoul.go.kr/") {
                    Link(destination: url) {
                        Label("서울 열린데이터광장에서 키 발급받기", systemImage: "arrow.up.right.square")
                    }
                }
            } header: {
                Text("데이터")
            } footer: {
                Text((settings.usesBuiltInKey ? "지금은 빌드할 때 넣은 인증키를 쓰고 있습니다. 여기에 다른 키를 넣으면 그 키를 씁니다. " : "‘실시간 지하철 인증키’를 발급받아 넣으세요. 비워 두면 공개 샘플 키를 써서 노선당 열차가 5대까지만 보입니다. ") + "여기에 넣은 키는 이 기기의 키체인에만 저장되며, 서울시 서버가 암호화 연결(HTTPS)을 지원하지 않아 조회할 때는 암호화 없이 전송됩니다. 공용 와이파이에서는 유의해 주세요.")
            }

            Section {
                Text("열차 운행 정보는 서울특별시 공공데이터(서울 열린데이터광장)를 사용하며, 실제 운행과 차이가 날 수 있습니다. 역 위치는 © OpenStreetMap contributors, 빠른 환승 위치와 역 사이 운행 시간은 서울교통공사(공공데이터포털·서울 열린데이터광장) 자료를, 코레일 구간의 운행 시간과 급행 정차역은 한국철도공사 시각표를 썼습니다. 이 앱은 위치 정보를 포함해 어떤 개인 정보도 수집하거나 외부로 보내지 않습니다.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                LabeledContent("버전", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
            } header: {
                Text("정보")
            }
        }
        .navigationTitle("설정")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refreshNotificationStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshNotificationStatus() } }
        }
        .onChange(of: settings.apiKey) { keyCheck = .idle }
        .onDisappear { showingKey = false }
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
