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
        CardScreen {
            CardGroup("알림", footer: "앱이 화면에 떠 있는 동안에만 실제 열차 위치를 확인합니다. 앱을 내려 두거나 화면이 꺼지면 예상 시각 기준의 알림만 울리고, 잠금 화면 표시도 예상 시각 기준으로 남은 시간만 줄어듭니다. 음성 읽기는 무음 모드에서도 소리가 나므로 이어폰을 쓸 때 켜는 것을 권합니다.") {
                if model.notificationsDenied {
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: {
                        HStack(spacing: 12) {
                            IconBubble(systemName: "bell.slash.fill", color: .orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("알림이 꺼져 있습니다")
                                    .font(.body.weight(.semibold))
                                Text("눌러서 켜 주세요. 꺼져 있으면 하차 알림이 울리지 않습니다.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 4)
                            Chevron()
                        }
                        .padding(14)
                        .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                }
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        CardToggle(icon: "bell.badge.fill", color: .red, title: "1정거장마다 알림 받기", isOn: $settings.stationAlerts)
                        CardDivider()
                        CardRow(icon: "figure.walk.departure", color: .orange, title: "하차·환승 알림",
                                subtitle: "\(settings.alightStopsBefore)정거장 전에 알립니다") {
                            Stepper("하차·환승 \(settings.alightStopsBefore)정거장 전에 알림", value: $settings.alightStopsBefore, in: 1...3)
                                .labelsHidden()
                        }
                        CardDivider()
                        CardToggle(icon: "speaker.wave.2.fill", color: .purple, title: "음성으로 읽기",
                                   subtitle: "하차·환승 알림을 소리 내어 읽습니다", isOn: $settings.voiceGuide)
                        CardDivider()
                        CardToggle(icon: "sun.max.fill", color: .yellow, title: "안내 중 화면 켜 두기", isOn: $settings.keepAwake)
                        CardDivider()
                        CardToggle(icon: "lock.iphone", color: .blue, title: "잠금 화면에 표시",
                                   subtitle: "다이내믹 아일랜드에도 함께 나옵니다", isOn: $settings.liveActivity)
                    }
                }
            }

            CardGroup("출발역", footer: "위치 접근을 허용한 경우에만 동작합니다. 위치는 기기 안에서 가까운 역을 찾는 데만 쓰고 저장하거나 전송하지 않습니다.") {
                Card(padding: 0) {
                    CardToggle(icon: "location.fill", color: .green, title: "가까운 역을 출발역으로",
                               subtitle: "앱을 열 때 현재 위치로 정합니다", isOn: $settings.autoDeparture)
                }
            }

            CardGroup("화면") {
                Card(padding: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            IconBubble(systemName: "circle.lefthalf.filled", color: .indigo)
                            Text("화면 모드")
                        }
                        Picker("화면 모드", selection: $settings.appearance) {
                            Text("시스템 설정").tag("system")
                            Text("라이트").tag("light")
                            Text("다크").tag("dark")
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }

            CardGroup("데이터", footer: (settings.usesBuiltInKey ? "지금은 빌드할 때 넣은 인증키를 쓰고 있습니다. 여기에 다른 키를 넣으면 그 키를 씁니다. " : "‘실시간 지하철 인증키’를 발급받아 넣으세요. 비워 두면 공개 샘플 키를 써서 노선당 열차가 5대까지만 보입니다. ") + "여기에 넣은 키는 이 기기의 키체인에만 저장되며, 서울시 서버가 암호화 연결(HTTPS)을 지원하지 않아 조회할 때는 암호화 없이 전송됩니다. 공용 와이파이에서는 유의해 주세요.") {
                Card(padding: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            IconBubble(systemName: "key.fill", color: .teal)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("실시간 지하철 인증키")
                                Text(settings.hasOwnKey ? "직접 넣은 키를 쓰는 중" : settings.usesBuiltInKey ? "빌드에 넣은 키를 쓰는 중" : "공개 샘플 키를 쓰는 중")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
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
                            .font(.body.monospaced())
                            Button {
                                showingKey.toggle()
                            } label: {
                                Image(systemName: showingKey ? "eye.slash" : "eye")
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(showingKey ? "인증키 가리기" : "인증키 보기")
                        }
                        .padding(.leading, 14)
                        .padding(.trailing, 8)
                        .padding(.vertical, 8)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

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
                                    case .idle: Text("인증키 확인")
                                    case .running:
                                        ProgressView().controlSize(.small)
                                        Text("확인하는 중")
                                    case .ok(let n): Label("정상 · 열차 \(n)대 수신", systemImage: "checkmark.circle.fill")
                                    case .failed: Label("확인 실패 · 다시 시도", systemImage: "xmark.circle.fill")
                                    }
                                }
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(keyCheckColor)
                                .background(keyCheckColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .disabled(keyCheck == .running)
                            if case .failed(let message) = keyCheck {
                                Text(message)
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }
                if let url = URL(string: "https://data.seoul.go.kr/") {
                    Link(destination: url) {
                        Card(padding: 0) {
                            CardRow(icon: "arrow.up.right", color: .blue, title: "키 발급받기", subtitle: "서울 열린데이터광장") {
                                Chevron()
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            CardGroup("정보") {
                Card(padding: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        CardRow(icon: "tram.fill", color: .gray, title: "버전") {
                            Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Divider()
                        Text("열차 운행 정보는 서울특별시 공공데이터(서울 열린데이터광장)를 사용하며, 실제 운행과 차이가 날 수 있습니다. 역 위치는 © OpenStreetMap contributors, 빠른 환승 위치와 역 사이 운행 시간은 서울교통공사(공공데이터포털·서울 열린데이터광장) 자료를, 코레일 구간의 운행 시간과 급행 정차역은 한국철도공사 시각표를 썼습니다. 이 앱은 위치 정보를 포함해 어떤 개인 정보도 수집하거나 외부로 보내지 않습니다.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(14)
                    }
                }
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

    private var keyCheckColor: Color {
        switch keyCheck {
        case .ok: .green
        case .failed: .red
        default: .accentColor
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
