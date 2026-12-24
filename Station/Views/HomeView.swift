import SwiftUI

enum Screen: Hashable {
    enum SearchPurpose: Hashable {
        case destination, departure, favorite
    }

    case search(SearchPurpose)
    case settings
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var stack: [Screen] = []
    @State private var editingCommute: Commute.Kind?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $stack) {
            List {
                Section {
                    routeCard
                        .listRowInsets(EdgeInsets())
                } header: {
                    Text("어디로 가시나요?")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .textCase(nil)
                        .padding(.bottom, 6)
                } footer: {
                    if model.departure == nil {
                        Text("처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다.")
                    }
                }

                Section {
                    ForEach(Commute.Kind.allCases) { kind in
                        commuteRow(kind)
                    }
                } header: {
                    Text("출퇴근")
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(model.favorites, id: \.self) { station in
                                Button {
                                    model.startTrip(to: station)
                                } label: {
                                    Label(station, systemImage: "star.fill")
                                        .labelStyle(.titleAndIcon)
                                        .font(.subheadline.weight(.medium))
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .contextMenu {
                                    Button("자주 가는 도착역에서 빼기", systemImage: "star.slash", role: .destructive) {
                                        model.toggleFavorite(station)
                                    }
                                }
                                .accessibilityHint("이 역까지 안내를 시작합니다")
                            }
                            Button {
                                stack.append(.search(.favorite))
                            } label: {
                                Label(model.favorites.isEmpty ? "역 추가" : "추가", systemImage: "plus")
                                    .labelStyle(.titleAndIcon)
                                    .font(.subheadline.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .tint(.secondary)
                            .accessibilityLabel("자주 가는 도착역 추가")
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("자주 가는 도착역")
                } footer: {
                    if !model.favorites.isEmpty {
                        Text("누르면 바로 안내를 시작하고, 길게 누르면 뺄 수 있습니다.")
                    }
                }

                Section {
                    if model.recents.isEmpty {
                        Text("안내를 시작하면 도착역이 여기에 남습니다.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.recents, id: \.self) { station in
                        Button {
                            model.startTrip(to: station)
                        } label: {
                            StationRow(name: station, icon: "clock.arrow.circlepath")
                        }
                        .swipeActions(edge: .trailing) {
                            Button("지우기", systemImage: "trash", role: .destructive) { model.removeRecent(station) }
                        }
                        .swipeActions(edge: .leading) {
                            Button(model.isFavorite(station) ? "빼기" : "자주 가는 역",
                                   systemImage: model.isFavorite(station) ? "star.slash" : "star") {
                                model.toggleFavorite(station)
                            }
                            .tint(.yellow)
                        }
                    }
                } header: {
                    HStack {
                        Text("최근 도착역")
                        Spacer()
                        if !model.recents.isEmpty {
                            Button("모두 지우기") { model.clearRecents() }
                                .font(.footnote)
                                .textCase(nil)
                        }
                    }
                }

                if let notice = dataNotice {
                    Section {
                        NavigationLink(value: Screen.settings) {
                            Label(notice, systemImage: "info.circle")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("스테이션")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                NavigationLink(value: Screen.settings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("설정")
            }
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .search(.destination):
                    StationSearchView(title: "도착역", prompt: "도착역 이름 또는 초성", exclude: model.departure) { station in
                        stack = []
                        model.startTrip(to: station)
                    }
                case .search(.departure):
                    StationSearchView(title: "출발역", prompt: "출발역 이름 또는 초성") { station in
                        model.departure = station
                        model.departureIsAuto = false
                        stack = []
                    }
                case .search(.favorite):
                    StationSearchView(title: "자주 가는 도착역", prompt: "역 이름 또는 초성") { station in
                        if !model.isFavorite(station) { model.toggleFavorite(station) }
                        stack = []
                    }
                case .settings:
                    SettingsView()
                }
            }
            .alert("확인해 주세요", isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { if !$0 { model.alertMessage = nil } })) {
                if model.departure == nil {
                    Button("출발역 정하기") { stack = [.search(.departure)] }
                }
                Button("확인", role: .cancel) {}
            } message: {
                Text(model.alertMessage ?? "")
            }
        }
        .sheet(item: $editingCommute) { kind in
            CommuteEditView(kind: kind)
                .preferredColorScheme(model.settings.colorScheme)
        }
        .task { await model.detectDeparture(userInitiated: false) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.detectDeparture(userInitiated: false) } }
        }
        .fullScreenCover(item: $model.trip) { tracker in
            TripView(tracker: tracker)
                .preferredColorScheme(model.settings.colorScheme)
        }
    }

    /// 출발역과 도착역을 위아래로 이은 카드.
    private var routeCard: some View {
        VStack(spacing: 0) {
            NavigationLink(value: Screen.search(.departure)) {
                HStack(spacing: 12) {
                    RouteDot(filled: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.departure != nil && model.departureIsAuto ? "출발 · 현재 위치에서 가까운 역" : "출발")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(model.departure ?? "출발역을 정해 주세요")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(model.departure == nil ? Color.accentColor : Color.primary)
                    }
                    Spacer()
                    if let departure = model.departure {
                        ForEach(StationDirectory.lines(of: departure)) { LineBadge(line: $0) }
                    }
                }
                .padding(.vertical, 10)
            }
            .padding(.horizontal, 16)

            Divider().padding(.leading, 44)

            Button {
                Task { await model.detectDeparture(userInitiated: true) }
            } label: {
                HStack(spacing: 12) {
                    Group {
                        if model.isLocating {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "location.fill").font(.caption)
                        }
                    }
                    .frame(width: 16)
                    Text("현재 위치에서 가까운 역을 출발역으로")
                        .font(.footnote)
                    Spacer()
                }
                .padding(.vertical, 9)
            }
            .buttonStyle(.borderless)
            .disabled(model.isLocating)
            .padding(.horizontal, 16)

            Divider().padding(.leading, 44)

            NavigationLink(value: Screen.search(.destination)) {
                HStack(spacing: 12) {
                    RouteDot(filled: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("도착")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("도착역을 검색해 주세요")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 10)
            }
            .padding(.horizontal, 16)
        }
    }

    /// 출근·퇴근 한 줄. 등록돼 있으면 누를 때 바로 안내를 시작하고, 오른쪽 버튼으로 고친다.
    @ViewBuilder
    private func commuteRow(_ kind: Commute.Kind) -> some View {
        if let commute = model.commute(kind) {
            HStack(spacing: 12) {
                Button {
                    model.startCommute(kind)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: kind.icon)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(commute.from) → \(commute.to)")
                                .foregroundStyle(.primary)
                            Text([kind.title, commute.alarmSummary.map { "\($0) 알림" }].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("이 경로로 안내를 시작합니다")
                Button("편집") { editingCommute = kind }
                    .font(.footnote)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        } else {
            Button {
                editingCommute = kind
            } label: {
                Label("\(kind.title) 경로 등록", systemImage: kind.icon)
            }
        }
    }

    private var dataNotice: String? {
        if model.settings.demoMode { return "시연 모드입니다. 가짜 운행 데이터로 동작합니다." }
        if model.settings.keyLooksWrong { return "인증키에 쓸 수 없는 글자가 있습니다. 설정에서 확인해 주세요." }
        if model.settings.hasOwnKey { return nil }
        return "샘플 키를 쓰고 있어 노선당 열차가 5대까지만 보입니다. 설정에서 인증키를 넣으면 전체 열차가 보입니다."
    }
}

private struct RouteDot: View {
    let filled: Bool

    var body: some View {
        Circle()
            .fill(filled ? Color.accentColor : Color.clear)
            .stroke(Color.accentColor, lineWidth: 2.5)
            .frame(width: 12, height: 12)
            .frame(width: 16)
            .accessibilityHidden(true)
    }
}

struct LineBadge: View {
    let line: SubwayLine

    var body: some View {
        Text(line.badge)
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, line.badge.count > 1 ? 8 : 0)
            .frame(minWidth: 26, minHeight: 26)
            .background(line.badgeColor, in: Capsule())
            .accessibilityLabel(line.name)
    }
}

struct StationRow: View {
    let name: String
    var icon: String?

    var body: some View {
        HStack(spacing: 10) {
            if let icon {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            Text(name).foregroundStyle(.primary)
            Spacer()
            ForEach(StationDirectory.lines(of: name)) { LineBadge(line: $0) }
        }
        .contentShape(Rectangle())
    }
}

/// 전 노선의 역을 이름으로 찾는 화면. 도착역·출발역·즐겨찾기 선택에 함께 쓴다.
struct StationSearchView: View {
    let title: String
    let prompt: String
    /// 목록에서 뺄 역 (도착역을 고를 때의 출발역)
    var exclude: String?
    let onSelect: (String) -> Void
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        let results = StationDirectory.search(query).filter { $0.name != exclude }
        List {
            ForEach(results) { entry in
                Button {
                    focused = false
                    onSelect(entry.name)
                } label: {
                    StationRow(name: entry.name)
                }
            }
        }
        .overlay {
            if results.isEmpty {
                ContentUnavailableView("찾는 역이 없어요", systemImage: "magnifyingglass",
                                       description: Text("‘\(query)’와 맞는 역이 없습니다. 역 이름의 일부나 초성(예: ㄱㄴ)으로 찾아보세요."))
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(prompt, text: $query)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit {
                        // 결과가 하나뿐이면 바로 고른다.
                        if results.count == 1 { onSelect(results[0].name) }
                    }
                if !query.isEmpty {
                    Button {
                        query = ""
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("검색어 지우기")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
    }
}
