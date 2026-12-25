import SwiftUI

/// 설정 > 개인 API 키 입력. 넣은 키가 있으면 빌드에 넣은 키 대신 그 키로 열차 위치를 받는다.
struct APIKeyView: View {
    @Environment(AppModel.self) private var model
    @State private var showingKey = false
    @State private var check: Check = .idle

    private enum Check: Equatable {
        case idle, running
        case ok(Int)
        case failed(String)
    }

    var body: some View {
        @Bindable var settings = model.settings
        List {
            Group {
                Section {
                    CardRows {
                        HStack {
                            Group {
                                if showingKey {
                                    TextField("인증키 붙여 넣기", text: $settings.apiKey)
                                } else {
                                    SecureField("인증키 붙여 넣기", text: $settings.apiKey)
                                }
                            }
                            .keyboardType(.asciiCapable)   // 키는 영문과 숫자뿐이라 한글 자판이 먼저 뜨지 않게 한다
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.password)
                            // 키는 글자 하나하나를 견줘 봐야 하므로 테마 글꼴 대신 고정폭으로 보여 준다.
                            .font(settings.apiKey.isEmpty ? Theme.font(.body) : .body.monospaced())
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
                                .font(Theme.font(.footnote))
                                .foregroundStyle(.red)
                        }
                        if settings.hasOwnKey {
                            Button("키 지우기", role: .destructive) { settings.apiKey = "" }
                        }
                    }
                } header: {
                    Text("개인 키").eyebrow()
                } footer: {
                    Text(usingText).note()
                }

                Section {
                    CardRows {
                        Button {
                            Task { await runCheck() }
                        } label: {
                            HStack(spacing: 8) {
                                switch check {
                                case .idle: Text("지금 쓰는 키 확인").fontWeight(.medium)
                                case .running:
                                    ProgressView().controlSize(.small)
                                    Text("확인하는 중")
                                case .ok(let n): Label("정상 · 열차 \(n)대 수신", systemImage: "checkmark.circle.fill")
                                case .failed: Label("확인 실패 · 다시 시도", systemImage: "xmark.circle.fill")
                                }
                            }
                        }
                        .tint(checkColor)
                        .disabled(check == .running || settings.keyLooksWrong)
                        if case .failed(let message) = check {
                            Text(message)
                                .font(Theme.font(.footnote))
                                .foregroundStyle(.red)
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
                                        .font(Theme.font(.footnote).weight(.medium))
                                }
                            }
                            .foregroundStyle(Theme.ink)
                        }
                    }
                } footer: {
                    Text("서울 열린데이터광장에서 ‘실시간 지하철 인증키’를 발급받아 넣습니다. 키 하나로 하루 \(SeoulTrainService.dailyQuota.formatted())번까지 조회할 수 있고, 확인도 한 번으로 셉니다. 넣은 키는 이 기기의 키체인에만 저장됩니다. 서울시 서버가 암호화 연결(HTTPS)을 지원하지 않아 조회할 때는 키가 암호화 없이 전송되니 공용 와이파이에서는 유의해 주세요.").note()
                }
            }
        }
        .cardList()
        .navigationTitle("개인 API 키")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings.apiKey) {
            check = .idle
            model.keyChanged()
        }
        .onDisappear { showingKey = false }
    }

    private var usingText: String {
        let settings = model.settings
        if settings.keyLooksWrong { return "넣은 키를 쓸 수 없어 조회가 되지 않습니다." }
        if settings.hasOwnKey { return "지금은 여기에 넣은 키로 열차 위치를 받습니다." }
        if settings.usesBuiltInKey { return "비어 있으면 앱에 들어 있는 기본 키를 씁니다. 여기에 키를 넣으면 그 키를 대신 씁니다." }
        return "비어 있으면 공개 샘플 키를 써서 노선당 열차가 5대까지만 보입니다."
    }

    private var checkColor: Color {
        switch check {
        case .ok: Theme.success
        case .failed: .red
        default: Theme.ink
        }
    }

    /// 지금 쓰는 키로 2호선을 한 번 조회해 본다.
    private func runCheck() async {
        guard let line = SubwayLine.all.first(where: { $0.name == "2호선" }) else { return }
        check = .running
        do {
            let trains = try await SeoulTrainService(key: model.settings.effectiveKey).trains(on: line)
            check = .ok(trains.count)
        } catch {
            check = .failed(error.localizedDescription)
        }
    }
}
