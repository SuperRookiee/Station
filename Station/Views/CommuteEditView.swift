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
            CardScreen {
                CardGroup("경로") {
                    VStack(spacing: 8) {
                        stationRow("출발역", value: from, field: .from)
                        stationRow("도착역", value: to, field: .to)
                    }
                    if from != nil || to != nil {
                        Button {
                            withAnimation { swap(&from, &to) }
                        } label: {
                            Label("출발역과 도착역 바꾸기", systemImage: "arrow.up.arrow.down")
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color.accentColor.opacity(0.14), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    if let from, let to, SubwayLine.transferKey(from) == SubwayLine.transferKey(to) {
                        Label("출발역과 도착역이 같습니다.", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .padding(.horizontal, 4)
                    }
                }

                CardGroup("알림", footer: alarm ? "알림을 누르면 이 경로로 바로 안내를 시작합니다." : "켜 두면 고른 요일의 그 시각에 알림이 울립니다.") {
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            CardToggle(icon: "alarm.fill", color: .orange, title: "정해진 시각에 알림", isOn: $alarm.animation())
                            if alarm {
                                CardDivider()
                                CardRow(icon: "clock.fill", color: .blue, title: "시각") {
                                    DatePicker("시각", selection: $time, displayedComponents: .hourAndMinute)
                                        .labelsHidden()
                                }
                                Divider()
                                HStack(spacing: 6) {
                                    ForEach(Commute.weekdayOrder, id: \.self) { day in
                                        let on = weekdays.contains(day)
                                        Button {
                                            if on { weekdays.remove(day) } else { weekdays.insert(day) }
                                        } label: {
                                            Text(Commute.weekdayNames[day] ?? "")
                                                .font(.subheadline.weight(.semibold))
                                                .frame(maxWidth: .infinity, minHeight: 38)
                                                .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
                                                .foregroundStyle(on ? Color.white : Color.primary)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("\(Commute.weekdayNames[day] ?? "")요일")
                                        .accessibilityAddTraits(on ? .isSelected : [])
                                    }
                                }
                                .padding(14)
                            }
                        }
                    }
                }

                if model.commute(kind) != nil {
                    Button(role: .destructive) {
                        model.deleteCommute(kind)
                        dismiss()
                    } label: {
                        Label("\(kind.title) 경로 지우기", systemImage: "trash")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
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

    /// 역을 고르는 카드. 골랐으면 그 역의 노선 색 카드로, 아직이면 점선 빈 칸으로 보인다.
    private func stationRow(_ title: String, value: String?, field: Field) -> some View {
        Button {
            picking = field
        } label: {
            if let value {
                StationCard(name: value, icon: field == .from ? "circle" : "circle.fill")
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("\(title) 선택")
                        .font(.headline)
                        .foregroundStyle(Color.accentColor)
                    Spacer()
                    Chevron()
                }
                .padding(.leading, 20)
                .padding(.trailing, 14)
                .frame(minHeight: 54)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .contentShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(value ?? "선택 안 함")")
        .accessibilityHint("눌러서 역을 고릅니다")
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
