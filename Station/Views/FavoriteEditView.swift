import SwiftUI

/// 즐겨찾기 경로와 알림 시각을 정하는 화면. 새로 만들 때는 `route`를 비워 둔다.
struct FavoriteEditView: View {
    /// 고칠 경로. 화면을 띄우는 쪽에서 `sheet(item:)`에 쓰도록 새 경로도 빈 값으로 넘긴다.
    let route: FavoriteRoute
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var from: String?
    @State private var to: String?
    @State private var via: String?
    @State private var name = ""
    @State private var alarm = false
    @State private var time = Date()
    @State private var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    @State private var picking: Field?

    private enum Field: Hashable {
        case from, via, to

        var title: String {
            switch self {
            case .from: "출발역"
            case .via: "경유역"
            case .to: "도착역"
            }
        }
    }

    private var isSaved: Bool { model.favorites.contains { $0.id == route.id } }

    private var canSave: Bool {
        guard let from, let to else { return false }
        return SubwayLine.transferKey(from) != SubwayLine.transferKey(to) && (!alarm || !weekdays.isEmpty)
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section {
                    CardRows {
                        TextField(FavoriteRoute.nextName(among: model.favorites.filter { $0.id != route.id }), text: $name)
                            .foregroundStyle(Theme.ink)
                            .submitLabel(.done)
                            .accessibilityLabel("승차권 이름")
                    }
                } header: {
                    Text("이름").eyebrow()
                } footer: {
                    Text("비워 두면 ‘경로 1’처럼 차례로 붙입니다.").note()
                }

                Section {
                    CardRows {
                        stationRow(.from, value: from)
                        stationRow(.via, value: via)
                            .swipeActions(edge: .trailing) {
                                if via != nil {
                                    Button("지우기", systemImage: "xmark", role: .destructive) { via = nil }
                                }
                            }
                        stationRow(.to, value: to)
                        if from != nil || to != nil {
                            Button("출발역과 도착역 바꾸기", systemImage: "arrow.up.arrow.down") {
                                withAnimation { swap(&from, &to) }
                            }
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.ink)
                        }
                    }
                } header: {
                    Text("경로").eyebrow()
                } footer: {
                    if let from, let to, SubwayLine.transferKey(from) == SubwayLine.transferKey(to) {
                        Text("출발역과 도착역이 같습니다.")
                            .foregroundStyle(.red)
                    } else if via != nil {
                        Text("경유역은 왼쪽으로 밀면 지울 수 있습니다.").note()
                    } else {
                        Text("경유역을 정하면 그 역을 거치는 길로 안내합니다.").note()
                    }
                }

                Section {
                    CardRows {
                        Toggle("정해진 시각에 알림", isOn: $alarm.animation())
                        if alarm {
                            DatePicker("시각", selection: $time, displayedComponents: .hourAndMinute)
                            HStack(spacing: 6) {
                                ForEach(FavoriteRoute.weekdayOrder, id: \.self) { day in
                                    let on = weekdays.contains(day)
                                    Button {
                                        if on { weekdays.remove(day) } else { weekdays.insert(day) }
                                    } label: {
                                        Text(FavoriteRoute.weekdayNames[day] ?? "")
                                            .font(Theme.font(.subheadline).weight(.medium))
                                            .frame(maxWidth: .infinity, minHeight: 36)
                                            .background(on ? Theme.ink : Theme.canvas, in: Circle())
                                            .foregroundStyle(on ? Theme.onInk : Theme.ink)
                                    }
                                    .buttonStyle(PressableButtonStyle())
                                    .accessibilityLabel("\(FavoriteRoute.weekdayNames[day] ?? "")요일")
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("알림").eyebrow()
                } footer: {
                    Text(alarm ? "알림을 누르면 이 경로로 바로 안내를 시작합니다." : "켜 두면 고른 요일의 그 시각에 알림이 울립니다.").note()
                }

                if isSaved {
                    Section {
                        CardRows {
                            Button("즐겨찾기에서 빼기", role: .destructive) {
                                model.deleteFavorite(route)
                                dismiss()
                            }
                        }
                    }
                }
                }
            }
            .toggleStyle(SwitchToggleStyle(tint: Theme.success))
            .cardList()
            .tint(Theme.tint)
            .navigationTitle(isSaved ? "즐겨찾기 편집" : "즐겨찾기 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("취소").barButtonText() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Text("저장").barButtonText() }
                        .disabled(!canSave)
                }
            }
            .navigationDestination(item: $picking) { field in
                StationSearchView(title: field.title, prompt: "역 이름 또는 초성") { station in
                    switch field {
                    case .from: from = station
                    case .via: via = station
                    case .to: to = station
                    }
                    picking = nil
                }
            }
        }
        .onAppear(perform: load)
    }

    /// 역을 고르는 줄. 고른 역은 노선 배지와 함께 오른쪽에 보인다.
    private func stationRow(_ field: Field, value: String?) -> some View {
        Button {
            picking = field
        } label: {
            HStack(spacing: 8) {
                Text(field.title)
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                if let value {
                    ViewThatFits(in: .horizontal) {
                        ForEach([3, 1, 0], id: \.self) { count in
                            HStack(spacing: 6) {
                                Text(value)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: count > 0, vertical: false)
                                HStack(spacing: 3) {
                                    ForEach(StationDirectory.lines(of: value).prefix(count)) { LineBadge(line: $0, compact: true) }
                                }
                            }
                        }
                    }
                } else {
                    Text(field == .via ? "없음" : "선택")
                        .fontWeight(Theme.detailWeight)
                        .foregroundStyle(Theme.ink)
                }
                Chevron()
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(field.title), \(value ?? "선택 안 함")")
        .accessibilityHint("눌러서 역을 고릅니다")
    }

    private func load() {
        from = route.from.isEmpty ? model.departure : route.from
        to = route.to.isEmpty ? nil : route.to
        via = route.via
        name = route.name ?? ""
        alarm = route.alarm
        time = route.time
        weekdays = route.weekdays
    }

    private func save() {
        guard let from, let to else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        var saved = route
        saved.from = from
        saved.to = to
        saved.via = via
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.name = trimmed.isEmpty ? nil : trimmed
        saved.alarm = alarm
        saved.hour = parts.hour ?? 8
        saved.minute = parts.minute ?? 0
        saved.weekdays = weekdays
        model.saveFavorite(saved)
        dismiss()
    }
}
