import SwiftUI

enum Screen: Hashable {
    enum SearchPurpose: Hashable {
        case departure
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
    @State private var editingFavorite: FavoriteRoute?
    @State private var query = ""
    @State private var searching = false
    /// 출발 준비 시트에 올린 도착역
    @State private var preparing: Preparing?
    /// 시트에서 시작하기로 한 도착역. 시트가 다 내려간 뒤에 안내 화면을 띄운다.
    @State private var starting: String?
    /// 누른 즐겨찾기에서 편집 화면이 펼쳐져 나오게 묶는 이름 공간
    @Namespace private var favoriteSpace
    /// 승차권에 적는 시각과, 어느 경로를 승차권으로 올릴지를 정하는 지금 시각
    @State private var now = Date()
    /// 지금 보이는 승차권의 경로. 아직 넘긴 적이 없으면 nil이고 맨 앞 장이 보인다.
    @State private var shownTicket: String?

    private struct Preparing: Identifiable {
        let station: String
        var id: String { station }
    }

    /// 도착역을 골랐을 때. 바로 떠나지 않고 출발 준비 시트를 올려 소요 시간을 보여 주고 경유역·간편 알림을 묻는다.
    private func prepare(_ station: String) {
        // 출발역이 없으면 물을 것이 없다. 먼저 출발역을 정하라고 알린다.
        guard model.departure != nil else { return model.startTrip(to: station) }
        preparing = Preparing(station: station)
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $stack) {
            Group {
                if searching || !query.isEmpty {
                    // 검색 칸에 글자를 넣으면 그 자리에서 도착역을 고른다.
                    StationResults(query: query, exclude: model.departure) { station in
                        searching = false
                        query = ""
                        prepare(station)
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
                        Image(systemName: "map").barButtonText()
                    }
                    .accessibilityLabel("노선도")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Screen.settings) {
                        Image(systemName: "gearshape").barButtonText()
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
        .sheet(item: $editingFavorite) { route in
            FavoriteEditView(route: route)
                .preferredColorScheme(model.settings.colorScheme)
                .zoomsFrom(route.id, in: favoriteSpace)
        }
        .sheet(item: $preparing, onDismiss: {
            if let station = starting {
                starting = nil
                model.startTrip(to: station)
            } else {
                // 떠나지 않고 닫았으면, 시트에서 정한 것이 보이지 않는 채로 다음 안내에 남지 않게 지운다.
                model.via = nil
                model.simpleNextTrip = false
            }
        }) { item in
            DepartSheet(destination: item.station) { starting = item.station }
                .preferredColorScheme(model.settings.colorScheme)
        }
        .task { await model.detectDeparture(userInitiated: false) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                now = Date()
                Task { await model.detectDeparture(userInitiated: false) }
            }
        }
        // 홈을 켜 둔 채로 있어도 도착 예정 시각이 묵지 않게 한다.
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { now = $0 }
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

            let featured = FavoriteRoute.featured(among: model.favorites, departure: model.departure, now: now)
            if let featured {
                // 즐겨찾기 경로를 승차권 한 장씩으로 놓고 옆으로 넘긴다. 지금 탈 만한 경로가 맨 앞이다.
                // 줄로 늘어놓으면 출발과 도착이 작아져 한눈에 읽히지 않으므로, 한 번에 한 장만 크게 보인다.
                let tickets = [featured] + model.favorites.filter { $0.id != featured.id }
                Section {
                    VStack(spacing: 14) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 10) {
                                ForEach(tickets) { route in
                                    TicketView(route: route, option: model.previewRoute(for: route), now: now) {
                                        model.startFavorite(route, autoPick: true)
                                    } edit: {
                                        editingFavorite = route
                                    }
                                    .zoomSource(route.id, in: favoriteSpace)
                                    .contextMenu { favoriteMenu(route) }
                                    // 다음 장이 있으면 그 끝이 살짝 보이게 해서 넘길 수 있다는 것을 알린다.
                                    .containerRelativeFrame(.horizontal) { width, _ in tickets.count > 1 ? width - 22 : width }
                                    .id(route.id)
                                }
                            }
                            .scrollTargetLayout()
                        }
                        .contentMargins(.horizontal, CardSlice.margin, for: .scrollContent)
                        .scrollTargetBehavior(.viewAligned)
                        .scrollPosition(id: $shownTicket)
                        // 승차권의 그림자가 잘리지 않게 한다.
                        .scrollClipDisabled()
                        // 장이 넘어간 것을 손끝으로도 알 수 있게 한다. 자주 넘기는 것이라 약하게 울린다.
                        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: shownTicket) { old, new in
                            old != nil && new != nil
                        }

                        HStack(spacing: 12) {
                            if tickets.count > 1 {
                                let shown = shownTicket ?? featured.id
                                HStack(spacing: 6) {
                                    ForEach(tickets) { route in
                                        Capsule()
                                            .fill(Theme.ink)
                                            .frame(width: route.id == shown ? 18 : 6, height: 6)
                                            .opacity(route.id == shown ? 1 : 0.3)
                                    }
                                }
                                .animation(.snappy, value: shown)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("즐겨찾기 \(tickets.count)개 가운데 \((tickets.firstIndex { $0.id == shown } ?? 0) + 1)번째. 옆으로 밀면 다른 경로가 나옵니다")
                            }
                            Spacer(minLength: 8)
                            Button {
                                editingFavorite = FavoriteRoute(from: "", to: "")
                            } label: {
                                Label("경로 추가", systemImage: "plus")
                                    .labelStyle(.titleAndIcon)
                                    .headerPill()
                            }
                            .buttonStyle(PressableButtonStyle())
                            .accessibilityLabel("즐겨찾기에 경로 추가")
                        }
                        .padding(.leading, CardSlice.margin + CardSlice.padding)
                        .padding(.trailing, CardSlice.margin)
                    }
                    // 목록의 양옆 여백 밖으로 내밀어, 승차권이 화면 끝에서 끝까지 넘어가게 한다.
                    .padding(.horizontal, -(CardSlice.margin + CardSlice.overhang))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } footer: {
                    if tickets.count > 1 {
                        Text("옆으로 밀면 다른 경로가 나옵니다. 길게 누르면 고치거나 뺄 수 있습니다.").finePrint()
                    }
                }
            } else {
                // 즐겨찾기가 아직 없으면 어디서 어디로 갈지가 색 판이다.
                Section {
                    CardRows(color: Theme.blockRoute, rule: Theme.blockRule, outlined: Theme.spec.blocksFollowScheme) {
                        placeRows(onBlock: true).onBlock()
                    }
                } footer: {
                    if model.departure == nil {
                        Text("처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다.").note()
                    }
                }

                Section {
                    CardRows {
                        Button {
                            editingFavorite = FavoriteRoute(from: "", to: "")
                        } label: {
                            Label("경로 추가", systemImage: "plus")
                                .font(Theme.font(.body).weight(.medium))
                                .foregroundStyle(Theme.ink)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("즐겨찾기에 경로 추가")
                    }
                } header: {
                    Text("즐겨찾기").sectionTitle()
                        .padding(.bottom, 4)
                } footer: {
                    Text("늘 타는 경로를 넣어 두면 출발역과 도착역이 적힌 승차권으로 맨 위에 올라옵니다.").finePrint()
                }
            }

            if featured != nil {
                // 즐겨찾기에 없는 곳으로 갈 때. 색 판은 승차권 하나뿐이므로 여기는 보통 카드로 둔다.
                Section {
                    CardRows {
                        placeRows(onBlock: false)
                    }
                } header: {
                    Text("다른 곳으로").sectionTitle()
                        .padding(.bottom, 4)
                }
            }

            if !model.recents.isEmpty {
                Section {
                    CardRows {
                        ForEach(model.recents, id: \.self) { station in
                            Button {
                                prepare(station)
                            } label: {
                                StationRow(name: station, icon: "clock")
                            }
                            .swipeActions(edge: .trailing) {
                                Button("지우기", systemImage: "trash", role: .destructive) { model.removeRecent(station) }
                            }
                            .swipeActions(edge: .leading) {
                                // 즐겨찾기는 경로이므로, 지금 출발역에서 이 역까지 가는 길을 넣는다.
                                if let departure = model.departure {
                                    let saved = model.favorite(from: departure, to: station, via: nil) != nil
                                    Button(saved ? "즐겨찾기 해제" : "즐겨찾기", systemImage: saved ? "star.slash.fill" : "star.fill") {
                                        model.toggleFavorite(from: departure, to: station, via: nil)
                                    }
                                    .tint(Theme.accent)
                                }
                            }
                            .accessibilityHint("이 역까지 가는 길을 보여 줍니다")
                        }
                    }
                } header: {
                    HStack {
                        Text("최근").sectionTitle()
                        Spacer()
                        Button { model.clearRecents() } label: {
                            Text("모두 지우기").headerPill()
                        }
                        .buttonStyle(PressableButtonStyle())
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

    // MARK: - 출발 · 도착

    /// 출발역과 도착역을 정하는 두 줄. 색 판 위에 놓일 때와 보통 카드에 놓일 때 글씨 색만 다르다.
    @ViewBuilder
    private func placeRows(onBlock: Bool) -> some View {
        let ink = onBlock ? Theme.onBlock : Theme.ink
        HStack(spacing: 8) {
            Button {
                stack.append(.search(.departure))
            } label: {
                placeRow(symbol: "smallcircle.filled.circle",
                         title: model.departure != nil && model.departureIsAuto ? "출발 · 가까운 역" : "출발",
                         value: model.departure, placeholder: "출발역 선택", ink: ink)
            }
            .buttonStyle(PressableButtonStyle())

            Button {
                Task { await model.detectDeparture(userInitiated: true) }
            } label: {
                if model.isLocating {
                    ProgressView()
                } else {
                    Image(systemName: "location.fill")
                }
            }
            .buttonStyle(CircleIconButtonStyle(size: 38, onBlock: onBlock))
            .disabled(model.isLocating)
            .accessibilityLabel("현재 위치에서 가까운 역을 출발역으로")
        }
        Button {
            searching = true
        } label: {
            placeRow(symbol: "mappin.and.ellipse", title: "도착", value: nil, placeholder: "도착역 검색", ink: ink)
        }
    }

    @ViewBuilder
    private func favoriteMenu(_ route: FavoriteRoute) -> some View {
        Button("편집", systemImage: "pencil") { editingFavorite = route }
        Button("즐겨찾기에서 빼기", systemImage: "star.slash", role: .destructive) { model.deleteFavorite(route) }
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
    private func placeRow(symbol: String, title: String, value: String?, placeholder: String, ink: Color) -> some View {
        let lines = value.map(StationDirectory.lines(of:)) ?? []
        return HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(Theme.font(.body).weight(.medium))
                .foregroundStyle(ink)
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
                                .foregroundStyle(ink)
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

extension View {
    /// 띄우는 화면이 이 자리에서 펼쳐져 나오게 한다. 이 전환이 없는 예전 시스템에서는 아무것도 하지 않는다.
    @ViewBuilder
    func zoomSource(_ id: some Hashable, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { matchedTransitionSource(id: id, in: namespace) } else { self }
    }

    /// `zoomSource`로 표시한 자리에서 펼쳐져 나오고, 닫으면 그 자리로 돌아간다.
    @ViewBuilder
    func zoomsFrom(_ id: some Hashable, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { navigationTransition(.zoom(sourceID: id, in: namespace)) } else { self }
    }
}
