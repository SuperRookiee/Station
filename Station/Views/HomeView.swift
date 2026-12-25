import SwiftUI

enum Screen: Hashable {
    enum SearchPurpose: Hashable {
        case departure, via, favorite
    }

    case search(SearchPurpose)
    case settings
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var stack: [Screen] = []
    @State private var editingCommute: Commute.Kind?
    @State private var query = ""
    @State private var searching = false

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $stack) {
            Group {
                if searching || !query.isEmpty {
                    // 검색 칸에 글자를 넣으면 그 자리에서 도착역을 고른다.
                    StationResults(query: query, exclude: model.departure) { station in
                        searching = false
                        query = ""
                        model.startTrip(to: station)
                    }
                } else {
                    home
                }
            }
            .navigationTitle("스테이션")
            .searchable(text: $query, isPresented: $searching, prompt: "도착역 검색")
            .autocorrectionDisabled()
            .toolbar {
                NavigationLink(value: Screen.settings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("설정")
            }
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .search(.departure):
                    StationSearchView(title: "출발역", prompt: "출발역 이름 또는 초성") { station in
                        model.departure = station
                        model.departureIsAuto = false
                        stack = []
                    }
                case .search(.via):
                    StationSearchView(title: "경유역", prompt: "거쳐 갈 역 이름 또는 초성", exclude: model.departure) { station in
                        model.via = station
                        stack = []
                    }
                case .search(.favorite):
                    StationSearchView(title: "즐겨찾기에 추가", prompt: "역 이름 또는 초성") { station in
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

    private var home: some View {
        List {
            Section {
                departureRow
                viaRow
                Button {
                    searching = true
                } label: {
                    placeRow(symbol: "mappin.circle.fill", tint: .red, title: "도착", value: nil, placeholder: "도착역 검색")
                }
            } footer: {
                if model.departure == nil {
                    Text("처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다.")
                } else if model.via != nil {
                    Text("경유역은 이번 안내에만 쓰입니다. 왼쪽으로 밀면 지울 수 있습니다.")
                }
            }

            Section {
                shortcuts
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } header: {
                Text("즐겨찾기")
            } footer: {
                Text("누르면 바로 안내를 시작합니다. 길게 누르면 고치거나 뺄 수 있습니다.")
            }

            if !model.recents.isEmpty {
                Section {
                    ForEach(model.recents, id: \.self) { station in
                        Button {
                            model.startTrip(to: station)
                        } label: {
                            StationRow(name: station, icon: "clock")
                        }
                        .swipeActions(edge: .trailing) {
                            Button("지우기", systemImage: "trash", role: .destructive) { model.removeRecent(station) }
                        }
                        .swipeActions(edge: .leading) {
                            Button(model.isFavorite(station) ? "즐겨찾기 해제" : "즐겨찾기",
                                   systemImage: model.isFavorite(station) ? "star.slash.fill" : "star.fill") {
                                model.toggleFavorite(station)
                            }
                            .tint(.yellow)
                        }
                        .accessibilityHint("이 역까지 안내를 시작합니다")
                    }
                } header: {
                    HStack {
                        Text("최근")
                        Spacer()
                        Button("모두 지우기") { model.clearRecents() }
                            .font(.subheadline)
                            .textCase(nil)
                    }
                }
            }

            if let notice = dataNotice {
                Section {
                    NavigationLink(value: Screen.settings) {
                        Label {
                            Text(notice)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } icon: {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .headerProminence(.increased)
    }

    // MARK: - 출발 · 경유 · 도착

    private var departureRow: some View {
        HStack(spacing: 0) {
            Button {
                stack.append(.search(.departure))
            } label: {
                placeRow(symbol: "smallcircle.filled.circle", tint: .accentColor,
                         title: model.departure != nil && model.departureIsAuto ? "출발 · 현재 위치에서 가까운 역" : "출발",
                         value: model.departure, placeholder: "출발역 선택")
            }
            .buttonStyle(.plain)

            Button {
                Task { await model.detectDeparture(userInitiated: true) }
            } label: {
                Group {
                    if model.isLocating {
                        ProgressView()
                    } else {
                        Image(systemName: "location.fill")
                    }
                }
                .frame(width: 44, height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(model.isLocating)
            .accessibilityLabel("현재 위치에서 가까운 역을 출발역으로")
        }
    }

    private var viaRow: some View {
        Button {
            stack.append(.search(.via))
        } label: {
            placeRow(symbol: "arrow.triangle.turn.up.right.circle.fill", tint: .orange,
                     title: "경유", value: model.via, placeholder: "경유역 추가")
        }
        .swipeActions(edge: .trailing) {
            if model.via != nil {
                Button("지우기", systemImage: "xmark", role: .destructive) { model.via = nil }
            }
        }
    }

    /// 경로를 정하는 한 줄: 아이콘, 작은 이름표, 역 이름(없으면 할 일), 노선 배지.
    private func placeRow(symbol: String, tint: Color, title: String, value: String?, placeholder: String) -> some View {
        let lines = value.map(StationDirectory.lines(of:)) ?? []
        return HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 28)
            // 글씨가 크거나 노선이 많아 자리가 모자라면 배지를 줄인다.
            ViewThatFits(in: .horizontal) {
                ForEach([3, 1, 0], id: \.self) { count in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title)
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                            Text(value ?? placeholder)
                                .foregroundStyle(value == nil ? Color.accentColor : Color.primary)
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: count > 0, vertical: false)
                        Spacer(minLength: 8)
                        HStack(spacing: 4) {
                            ForEach(lines.prefix(count)) { LineBadge(line: $0, compact: true) }
                        }
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(value ?? placeholder)")
    }

    // MARK: - 즐겨찾기: 출근·퇴근과 자주 가는 역

    private var shortcuts: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(Commute.Kind.allCases) { kind in
                    commuteShortcut(kind)
                }
                ForEach(model.favorites, id: \.self) { station in
                    let line = StationDirectory.lines(of: station).first
                    Button {
                        model.startTrip(to: station)
                    } label: {
                        Shortcut(title: station, subtitle: line?.name) {
                            Group {
                                if let line, line.badge.count <= 2 {
                                    Text(line.badge).font(.title3.bold())
                                } else {
                                    Image(systemName: "tram.fill").font(.title3)
                                }
                            }
                            .foregroundStyle(.white)
                        } background: {
                            line?.badgeColor ?? Color.gray
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("즐겨찾기에서 빼기", systemImage: "star.slash", role: .destructive) { model.toggleFavorite(station) }
                    }
                    .accessibilityLabel(station)
                    .accessibilityHint("이 역까지 안내를 시작합니다")
                }
                Button {
                    stack.append(.search(.favorite))
                } label: {
                    Shortcut(title: "추가", subtitle: nil) {
                        Image(systemName: "plus").font(.title3.weight(.medium)).foregroundStyle(Color.accentColor)
                    } background: {
                        Color(.secondarySystemGroupedBackground)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("즐겨찾기에 역 추가")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
        }
    }

    /// 출근·퇴근. 등록돼 있으면 누를 때 바로 안내를 시작하고, 아니면 등록 화면을 연다.
    private func commuteShortcut(_ kind: Commute.Kind) -> some View {
        let commute = model.commute(kind)
        return Button {
            if commute != nil { model.startCommute(kind) } else { editingCommute = kind }
        } label: {
            Shortcut(title: kind.title, subtitle: commute?.to ?? "등록", subtitleTint: commute == nil ? .accentColor : nil) {
                Image(systemName: kind.icon).font(.title3).foregroundStyle(Color.accentColor)
            } background: {
                Color(.secondarySystemGroupedBackground)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(commute == nil ? "\(kind.title) 경로 등록" : "\(kind.title) 경로 편집", systemImage: "pencil") { editingCommute = kind }
            if commute != nil {
                Button("\(kind.title) 경로 지우기", systemImage: "trash", role: .destructive) { model.deleteCommute(kind) }
            }
        }
        .accessibilityLabel(commute.map { "\(kind.title), \($0.from)에서 \($0.to)" } ?? "\(kind.title) 경로 등록")
        .accessibilityHint(commute == nil ? "" : "이 경로로 안내를 시작합니다")
    }

    private var dataNotice: String? {
        if model.settings.keyLooksWrong { return "인증키에 쓸 수 없는 글자가 있습니다. 설정에서 확인해 주세요." }
        if !model.settings.usesSampleKey { return nil }
        return "샘플 키를 쓰고 있어 노선당 열차가 5대까지만 보입니다. 설정에서 인증키를 넣으면 전체 열차가 보입니다."
    }
}

/// 동그란 바로 가기 하나: 동그라미, 그 아래 이름과 작은 설명.
private struct Shortcut<Symbol: View, Background: ShapeStyle>: View {
    let title: String
    let subtitle: String?
    var subtitleTint: Color?
    @ViewBuilder var symbol: Symbol
    var background: () -> Background
    /// 글씨를 키우면 이름이 들어갈 자리도 함께 넓힌다.
    @ScaledMetric(relativeTo: .footnote) private var width: CGFloat = 70

    var body: some View {
        VStack(spacing: 6) {
            symbol
                .frame(width: 60, height: 60)
                .background(background(), in: Circle())
            VStack(spacing: 1) {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(subtitleTint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .frame(width: max(width, 70))
        .contentShape(Rectangle())
    }
}
