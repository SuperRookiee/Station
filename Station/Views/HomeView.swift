import SwiftUI

enum Screen: Hashable {
    enum SearchPurpose: Hashable {
        case departure, via, favorite
    }

    case search(SearchPurpose)
    case settings
    case themes
    case apiKey
    case map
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
            // 큰 제목 줄을 따로 두지 않고, 앱 이름은 막대 왼쪽에 적는다.
            .navigationTitle("스테이션")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, isPresented: $searching, prompt: "도착역 검색")
            .autocorrectionDisabled()
            .toolbar {
                // 막대 가운데의 제목 자리는 비우고, 왼쪽에 앱 이름을 적는다.
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                if #available(iOS 26.0, *) {
                    // 새 시스템은 막대의 항목마다 유리 바탕을 깐다. 이름은 버튼이 아니므로 바탕 없이 둔다.
                    ToolbarItem(placement: .topBarLeading) { appName }
                        .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) { appName }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Screen.map) {
                        Image(systemName: "map")
                    }
                    .accessibilityLabel("노선도")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Screen.settings) {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("설정")
                }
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
                case .themes:
                    ThemePickerView()
                case .apiKey:
                    APIKeyView()
                case .map:
                    NetworkMapView()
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
        // 안내가 있는 동안 화면을 띄워 둔다. 경로를 바꾸면 안내(`trip`)가 새것으로 바뀌는데,
        // 그때마다 화면을 내렸다 다시 올리지 않고 띄워 둔 채 내용만 바꾼다.
        .fullScreenCover(isPresented: Binding(get: { model.trip != nil }, set: { _ in })) {
            TripCover()
                .preferredColorScheme(model.settings.colorScheme)
        }
    }

    private var home: some View {
        List {
            // 경고는 놓치지 않게 맨 위에 둔다.
            if model.quotaExceededToday {
                Section {
                    CardRows(color: Theme.blockAlert, outlined: Theme.spec.blocksFollowScheme) {
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("오늘 실시간 조회 횟수를 모두 썼습니다")
                                    .font(Theme.font(.subheadline).weight(.semibold))
                                Text("하루 \(SeoulTrainService.dailyQuota.formatted())번까지만 받을 수 있어, 내일까지 실시간 조회가 어렵습니다. 간편 알림은 사용할 수 있어요.")
                                    .font(Theme.font(.footnote))
                            }
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                        .onBlock()
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            // 어디서 어디로 갈지. 이 화면의 색 판이다.
            Section {
                CardRows(color: Theme.blockRoute, rule: Theme.blockRule, outlined: Theme.spec.blocksFollowScheme) {
                    Group {
                        departureRow
                        viaRow
                        Button {
                            searching = true
                        } label: {
                            placeRow(symbol: "mappin.and.ellipse", title: "도착", value: nil, placeholder: "도착역 검색")
                        }
                    }
                    .onBlock()
                }
            } footer: {
                if model.departure == nil {
                    Text("처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다.").note()
                } else if model.via != nil {
                    Text("경유역은 이번 안내에만 쓰입니다. 왼쪽으로 밀면 지울 수 있습니다.").note()
                }
            }

            // 경로 카드에 바로 붙이면 두 카드의 둥근 모서리가 맞닿아 한 덩어리로도 따로로도 보이지 않는다.
            // 구역을 나눠 다른 카드들과 같은 간격을 두고, 설명도 스위치 바로 아래에 둔다.
            Section {
                CardRows {
                    Toggle("간편 알림", isOn: Binding(get: { model.simpleNextTrip }, set: { model.simpleNextTrip = $0 }))
                        .font(Theme.font(.subheadline).weight(.medium))
                        .tint(Theme.tint)
                }
            } footer: {
                if model.simpleNextTrip {
                    Text("이번 안내는 열차를 조회하지 않습니다. 탑승 후 ‘지금 출발’을 누르면 역간 운행 시간으로 알립니다.").note()
                }
            }

            Section {
                // 출발·도착이나 최근 목록처럼 카드 안에 넣어, 어디까지가 즐겨찾기인지 보이게 한다.
                CardRows(insets: EdgeInsets()) {
                    shortcuts
                        // 옆으로 미는 줄이 카드의 둥근 모서리 밖으로 비치지 않게 한다.
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous))
                        .padding(.horizontal, -CardSlice.overhang)
                }
            } header: {
                HStack {
                    Text("즐겨찾기").sectionTitle()
                    Spacer()
                    // 길게 누르는 방법을 몰라도 출근·퇴근 경로를 고칠 수 있게 눈에 보이는 단추를 둔다.
                    // 아직 없는 경로는 여기서 등록하게 되므로, 메뉴에 지금 상태를 함께 적는다.
                    Menu {
                        ForEach(Commute.Kind.allCases, id: \.self) { kind in
                            Button {
                                editingCommute = kind
                            } label: {
                                Label("\(kind.title) 경로", systemImage: kind.icon)
                                Text(model.commute(kind).map { "\($0.from) → \($0.to)" } ?? "아직 없음 · 눌러서 등록")
                            }
                        }
                    } label: {
                        Label("출퇴근 경로 편집", systemImage: "pencil")
                            .labelStyle(.titleAndIcon)
                            .headerPill()
                    }
                }
                .pillAtCardEdge()
                .padding(.bottom, 4)
            } footer: {
                Text("누르면 바로 안내를 시작합니다. 길게 눌러도 고치거나 뺄 수 있습니다.").finePrint()
            }

            if !model.recents.isEmpty {
                Section {
                    CardRows {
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
                                .tint(Theme.accent)
                            }
                            .accessibilityHint("이 역까지 안내를 시작합니다")
                        }
                    }
                } header: {
                    HStack {
                        Text("최근").sectionTitle()
                        Spacer()
                        Button { model.clearRecents() } label: {
                            Text("모두 지우기").headerPill()
                        }
                        .buttonStyle(.plain)
                    }
                    .pillAtCardEdge()
                    .padding(.bottom, 4)
                }
            }

            if let notice = dataNotice {
                Section {
                    CardRows(color: Theme.blockNotice, outlined: Theme.spec.blocksFollowScheme) {
                        NavigationLink(value: Screen.apiKey) {
                            Label {
                                Text(notice)
                                    .font(Theme.font(.footnote))
                            } icon: {
                                Image(systemName: "info.circle.fill")
                            }
                        }
                        .onBlock()
                    }
                }
            }
        }
        .cardList()
        // 큰 제목이 없으므로 목록이 막대 바로 아래에서 시작하게 위쪽 여백을 줄인다.
        .contentMargins(.top, 8, for: .scrollContent)
    }

    // MARK: - 출발 · 경유 · 도착

    private var departureRow: some View {
        HStack(spacing: 8) {
            Button {
                stack.append(.search(.departure))
            } label: {
                placeRow(symbol: "smallcircle.filled.circle",
                         title: model.departure != nil && model.departureIsAuto ? "출발 · 가까운 역" : "출발",
                         value: model.departure, placeholder: "출발역 선택")
            }
            .buttonStyle(.plain)

            Button {
                Task { await model.detectDeparture(userInitiated: true) }
            } label: {
                if model.isLocating {
                    ProgressView()
                } else {
                    Image(systemName: "location.fill")
                }
            }
            .buttonStyle(CircleIconButtonStyle(size: 38, onBlock: true))
            .disabled(model.isLocating)
            .accessibilityLabel("현재 위치에서 가까운 역을 출발역으로")
        }
    }

    private var viaRow: some View {
        Button {
            stack.append(.search(.via))
        } label: {
            placeRow(symbol: "arrow.triangle.turn.up.right.circle", title: "경유", value: model.via, placeholder: "경유역 추가")
        }
        .swipeActions(edge: .trailing) {
            if model.via != nil {
                Button("지우기", systemImage: "xmark", role: .destructive) { model.via = nil }
            }
        }
    }

    /// 경로를 정하는 한 줄: 아이콘, 작은 이름표, 역 이름(없으면 할 일), 노선 배지.
    /// 막대 왼쪽의 앱 아이콘과 이름
    private var appName: some View {
        HStack(spacing: 9) {
            AppMark()
            Text("스테이션")
                .font(Theme.font(.title2).weight(Theme.displayWeight))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
        .fixedSize()
        .padding(.leading, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// 정한 역은 굵게, 아직 정하지 않은 자리는 가늘게 적어 굵기로 구분한다.
    private func placeRow(symbol: String, title: String, value: String?, placeholder: String) -> some View {
        let lines = value.map(StationDirectory.lines(of:)) ?? []
        return HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(Theme.font(.body).weight(.medium))
                .foregroundStyle(Theme.onBlock)
                .frame(width: 24)
            // 글씨가 크거나 노선이 많아 자리가 모자라면 배지를 줄인다.
            ViewThatFits(in: .horizontal) {
                ForEach([3, 1, 0], id: \.self) { count in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title)
                                .eyebrow()
                            Text(value ?? placeholder)
                                .font(Theme.font(.title3).weight(value == nil ? Theme.detailWeight : .semibold))
                                .tracking(-0.2)
                                .foregroundStyle(Theme.onBlock)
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
        .padding(.vertical, 4)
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
                                    Text(line.badge).font(Theme.font(.title3).weight(.semibold))
                                } else {
                                    Image(systemName: "tram.fill").font(Theme.font(.title3))
                                }
                            }
                            .foregroundStyle(line?.onBadge ?? .white)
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
                        Image(systemName: "plus").font(Theme.font(.title3).weight(.medium)).foregroundStyle(Theme.ink)
                    } background: {
                        Theme.canvas
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("즐겨찾기에 역 추가")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
    }

    /// 출근·퇴근. 등록돼 있으면 누를 때 바로 안내를 시작하고, 아니면 등록 화면을 연다.
    private func commuteShortcut(_ kind: Commute.Kind) -> some View {
        let commute = model.commute(kind)
        return Button {
            if commute != nil { model.startCommute(kind) } else { editingCommute = kind }
        } label: {
            // 등록한 경로는 검은 동그라미로 채워, 아직 비어 있는 것과 구분한다.
            Shortcut(title: kind.title, subtitle: commute?.to ?? "등록") {
                Image(systemName: kind.icon).font(Theme.font(.title3)).foregroundStyle(commute == nil ? Theme.ink : Theme.onInk)
            } background: {
                commute == nil ? Theme.canvas : Theme.ink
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
        if model.settings.keyLooksWrong { return "개인 API 키에 쓸 수 없는 글자가 있습니다. 설정에서 확인해 주세요." }
        if !model.settings.usesSampleKey { return nil }
        return "공개 샘플 키를 쓰고 있어 노선당 열차가 5대까지만 보입니다. 설정에서 개인 API 키를 넣으면 전체 열차가 보입니다."
    }
}

/// 띄워 둔 안내 화면의 내용. 안내가 끝나 화면이 내려가는 동안에도 비지 않게 마지막 안내를 붙들고 있는다.
private struct TripCover: View {
    @Environment(AppModel.self) private var model
    @State private var last: TripTracker?

    var body: some View {
        Group {
            if let tracker = model.trip ?? last {
                TripView(tracker: tracker)
            }
        }
        .onChange(of: model.trip?.id, initial: true) {
            if let trip = model.trip { last = trip }
        }
    }
}

/// 동그란 바로 가기 하나: 동그라미, 그 아래 이름과 작은 설명.
private struct Shortcut<Symbol: View, Background: ShapeStyle>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder var symbol: Symbol
    var background: () -> Background
    /// 글씨를 키우면 이름이 들어갈 자리도 함께 넓힌다.
    @ScaledMetric(relativeTo: .footnote) private var width: CGFloat = 70

    var body: some View {
        VStack(spacing: 7) {
            symbol
                .frame(width: 60, height: 60)
                .background(background(), in: Circle())
                // 카드 위에서 빈 동그라미의 테두리가 흐려지지 않게 가는 선을 두른다.
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
            VStack(spacing: 2) {
                Text(title)
                    .font(Theme.font(.footnote).weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.font(.caption2).monospaced())
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .frame(width: max(width, 70))
        .contentShape(Rectangle())
    }
}
