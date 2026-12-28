import SwiftUI

/// 도착역을 고른 뒤 올라오는 출발 준비 시트.
/// 경유역과 간편 알림처럼 가끔만 쓰는 것을 홈에 늘 놓아 두지 않고, 떠나기 직전에 한 번만 묻는다.
/// 소요 시간은 역 사이 운행 시간으로 셈하므로, 여기서 마음을 바꿔도 조회 횟수를 쓰지 않는다.
struct DepartSheet: View {
    let destination: String
    /// 안내를 시작하기로 했을 때. 시트가 다 내려간 뒤에 안내 화면을 띄우는 일은 부르는 쪽이 맡는다.
    let start: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pickingVia = false
    /// 경유역을 찾는 동안에는 자판과 목록이 들어가도록 시트를 끝까지 올린다.
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        @Bindable var model = model
        let route = model.previewRoute(to: destination)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 이 시트의 색 판: 어디서 어디로, 얼마나 걸리는지.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(model.departure ?? "") 출발").eyebrow()
                        Text("\(destination)까지")
                            .font(Theme.font(.title).weight(Theme.displayWeight))
                            .tracking(-0.6)
                        Group {
                            if let route {
                                Text("약 \(max(1, Int((route.seconds / 60).rounded())))분 · \(route.transfers == 0 ? "환승 없음" : "환승 \(route.transfers)회")")
                                    .contentTransition(.numericText())
                            } else {
                                Text("이 경로는 찾지 못했습니다. 경유역을 바꾸거나 지워 보세요.")
                            }
                        }
                        .font(Theme.font(.subheadline).weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .colorBlock(Theme.blockRoute)
                    .accessibilityElement(children: .combine)

                    HStack(spacing: 8) {
                        Button {
                            pickingVia = true
                        } label: {
                            HStack {
                                Label(model.via.map { "\($0) 경유" } ?? "경유역 추가", systemImage: "arrow.triangle.turn.up.right.circle")
                                    .font(Theme.font(.subheadline).weight(.medium))
                                Spacer(minLength: 8)
                                if model.via == nil { Chevron() }
                            }
                            .foregroundStyle(Theme.ink)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableButtonStyle())
                        if model.via != nil {
                            Button {
                                withAnimation(.snappy) { model.via = nil }
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .buttonStyle(CircleIconButtonStyle(size: 34))
                            .accessibilityLabel("경유역 지우기")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }

                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("간편 알림", isOn: $model.simpleNextTrip.animation(.snappy))
                            .font(Theme.font(.subheadline).weight(.medium))
                            .foregroundStyle(Theme.ink)
                            .tint(Theme.tint)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        if model.simpleNextTrip {
                            Text("실시간 조회 없이 예상 시간에 알립니다. 탑승 후 ‘지금 출발’을 누르세요.")
                                .finePrint()
                                .padding(.horizontal, 4)
                                .transition(.opacity)
                        }
                    }

                    Button {
                        start()
                        dismiss()
                    } label: {
                        Text("안내 시작").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(kind: .primary, feedback: .impact(weight: .heavy)))
                    .disabled(route == nil)
                    .padding(.top, 4)
                }
                .padding(20)
                .animation(.snappy, value: model.via)
            }
            .background(Theme.canvas)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $pickingVia) {
                StationSearchView(title: "경유역", prompt: "거쳐 갈 역 이름 또는 초성", exclude: model.departure) { station in
                    model.via = station
                    pickingVia = false
                }
            }
        }
        .tint(Theme.tint)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: pickingVia) { _, picking in
            withAnimation { detent = picking ? .large : .medium }
        }
    }
}
