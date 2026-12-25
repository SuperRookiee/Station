import SwiftUI

extension Commute.Kind: Identifiable {
    var id: String { rawValue }
}

/// 출근·퇴근 경로와 알림 시각을 정하는 화면.
struct CommuteEditView: View {
    let kind: Commute.Kind
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var from: String?
    @State private var to: String?
    @State private var via: String?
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
                            .fontWeight(.medium)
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
                                ForEach(Commute.weekdayOrder, id: \.self) { day in
                                    let on = weekdays.contains(day)
                                    Button {
                                        if on { weekdays.remove(day) } else { weekdays.insert(day) }
                                    } label: {
                                        Text(Commute.weekdayNames[day] ?? "")
                                            .font(Theme.font(.subheadline).weight(.medium))
                                            .frame(maxWidth: .infinity, minHeight: 36)
                                            .background(on ? Theme.ink : Theme.canvas, in: Circle())
                                            .foregroundStyle(on ? Theme.onInk : Theme.ink)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(Commute.weekdayNames[day] ?? "")요일")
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

                if model.commute(kind) != nil {
                    Section {
                        CardRows {
                            Button("\(kind.title) 경로 지우기", role: .destructive) {
                                model.deleteCommute(kind)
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
            .navigationTitle("\(kind.title) 경로")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { save() }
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
        if let saved = model.commute(kind) {
            from = saved.from
            to = saved.to
            via = saved.via
            alarm = saved.alarm
            time = saved.time
            weekdays = saved.weekdays
        } else {
            // 퇴근은 출근 경로를 뒤집은 것에서 시작하면 편하다.
            if kind == .home, let work = model.commute(.work) {
                from = work.to
                to = work.from
            } else {
                from = model.departure
            }
            time = Calendar.current.date(from: DateComponents(hour: kind == .work ? 8 : 18, minute: 0)) ?? Date()
        }
    }

    private func save() {
        guard let from, let to else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        model.saveCommute(Commute(kind: kind, from: from, to: to, via: via, alarm: alarm,
                                  hour: parts.hour ?? 8, minute: parts.minute ?? 0, weekdays: weekdays))
        dismiss()
    }
}
