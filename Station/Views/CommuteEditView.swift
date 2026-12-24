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
    @State private var alarm = false
    @State private var time = Date()
    @State private var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    @State private var picking: Field?

    private enum Field: Hashable {
        case from, to
    }

    private var canSave: Bool {
        guard let from, let to else { return false }
        return SubwayLine.transferKey(from) != SubwayLine.transferKey(to) && (!alarm || !weekdays.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    stationRow("출발역", value: from, field: .from)
                    stationRow("도착역", value: to, field: .to)
                    if from != nil || to != nil {
                        Button("출발역과 도착역 바꾸기", systemImage: "arrow.up.arrow.down") { swap(&from, &to) }
                            .font(.subheadline)
                    }
                } header: {
                    Text("경로")
                } footer: {
                    if let from, let to, SubwayLine.transferKey(from) == SubwayLine.transferKey(to) {
                        Text("출발역과 도착역이 같습니다.").foregroundStyle(.red)
                    }
                }

                Section {
                    Toggle("정해진 시각에 알림", isOn: $alarm)
                    if alarm {
                        DatePicker("시각", selection: $time, displayedComponents: .hourAndMinute)
                        HStack(spacing: 6) {
                            ForEach(Commute.weekdayOrder, id: \.self) { day in
                                let on = weekdays.contains(day)
                                Button {
                                    if on { weekdays.remove(day) } else { weekdays.insert(day) }
                                } label: {
                                    Text(Commute.weekdayNames[day] ?? "")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 36)
                                        .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
                                        .foregroundStyle(on ? Color.white : Color.primary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(Commute.weekdayNames[day] ?? "")요일")
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                } header: {
                    Text("알림")
                } footer: {
                    Text(alarm ? "알림을 누르면 이 경로로 바로 안내를 시작합니다." : "켜 두면 고른 요일의 그 시각에 알림이 울립니다.")
                }

                if model.commute(kind) != nil {
                    Section {
                        Button("\(kind.title) 경로 지우기", role: .destructive) {
                            model.deleteCommute(kind)
                            dismiss()
                        }
                    }
                }
            }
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
                StationSearchView(title: field == .from ? "출발역" : "도착역", prompt: "역 이름 또는 초성") { station in
                    if field == .from { from = station } else { to = station }
                    picking = nil
                }
            }
        }
        .onAppear(perform: load)
    }

    private func stationRow(_ title: String, value: String?, field: Field) -> some View {
        Button {
            picking = field
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                Text(value ?? "선택")
                    .foregroundStyle(value == nil ? Color.accentColor : Color.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func load() {
        if let saved = model.commute(kind) {
            from = saved.from
            to = saved.to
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
        model.saveCommute(Commute(kind: kind, from: from, to: to, alarm: alarm,
                                  hour: parts.hour ?? 8, minute: parts.minute ?? 0, weekdays: weekdays))
        dismiss()
    }
}
