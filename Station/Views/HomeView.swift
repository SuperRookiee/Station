import SwiftUI

enum Screen: Hashable {
    enum SearchPurpose: Hashable {
        case departure
        case destination
    }

    case search(SearchPurpose)
    case settings
    case pass
    case themes
    case fonts
    case apiKey
    case map
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tripSource: String?
    @State private var nearbyChanged = false
    @State private var stack: [Screen] = []
    @State private var editingFavorite: FavoriteRoute?
    @State private var query = ""
    @State private var searching = false
    /// 아래쪽 검색 칸에 자판이 올라와 있는지
    @FocusState private var searchFocused: Bool
    /// 출발 준비 시트에 올린 도착역
    @State private var preparing: Preparing?
    /// 시트에서 시작하기로 한 도착역. 시트가 다 내려간 뒤에 안내 화면을 띄운다.
    @State private var starting: String?
    /// 누른 즐겨찾기에서 편집 화면이 펼쳐져 나오게 묶는 이름 공간
    @Namespace private var favoriteSpace
    /// 승차권에 적는 시각과, 어느 경로를 승차권으로 올릴지를 정하는 지금 시각
    @State private var now = Date()
    /// 겹쳐 둔 승차권 가운데 꺼낸 경로. nil이면 모두 겹쳐 둔 상태다.
    @State private var pulledTicket: String?
    @State private var quotaExpanded = false
    @State private var turningPage = false
    /// 길게 눌러 고치거나 뺄지 묻고 있는 경로
    @State private var heldFavorite: FavoriteRoute?
    /// 정말 뺄지 묻고 있는 경로
    @State private var removingFavorite: FavoriteRoute?

    /// 꺼내 놓은 승차권의 경로. 꺼낸 동안에는 홈이 이 한 장과 그 상세만 보인다.
    private var pulledRoute: FavoriteRoute? {
        model.favorites.first { $0.id == pulledTicket }
    }

    /// 겹쳐 두는 승차권의 순서(뒤에서 앞). 즐겨찾기에 둔 순서를 따르되, 지금 탈 만한 경로를 맨 앞에 두어 그 장만 다 보이게 한다.
    private var tickets: [FavoriteRoute] {
        guard let featured = FavoriteRoute.featured(among: model.favorites, departure: model.departure, now: now) else { return [] }
        return model.favorites.filter { $0.id != featured.id } + [featured]
    }

    /// 홈 헤더에 적힌 지금 출발역에서 떠나는 경로인지
    private func startsHere(_ route: FavoriteRoute) -> Bool {
        model.departure.map { SubwayLine.transferKey($0) == SubwayLine.transferKey(route.from) } ?? false
    }

    /// 꺼낸 승차권을 다시 겹쳐 둔다. 상세에서 켠 간편 알림이 보이지 않는 채로 다음 안내에 남지 않게 지운다.
    private func closeTicket() {
        turningPage = false
        pulledTicket = nil
        model.simpleNextTrip = false
    }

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
            .animation(.easeOut(duration: 0.18), value: searching || !query.isEmpty)
            // 시스템의 위쪽 막대 대신 출발역을 적은 헤더를 둔다.
            // 노선도와 내 경로는 손이 닿기 쉬운 아래쪽 검색 칸 옆에, 설정은 헤더의 GPS 옆에 둔다.
            .navigationTitle("스테이션")
            // 숨긴 막대라도 큰 제목으로 두면, 검색 칸이 달린 화면(출발역 찾기)에서 돌아올 때
            // 큰 제목과 검색 칸의 자리가 그대로 남아 헤더 위가 빈다. 작은 제목으로 두어 남길 자리를 없앤다.
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                // 밀어 올린 내용이 시계와 배터리 표시 밑으로 비치지 않게 헤더 뒤로 바탕을 위 끝까지 깐다.
                // 검색하는 동안에는 헤더를 치워 결과를 넓게 보인다.
                Group {
                    if searching || !query.isEmpty {
                        Color.clear.frame(height: 1)
                    } else if let route = pulledRoute {
                        ticketBar(route)
                            .transition(.opacity)
                    } else {
                        VStack(spacing: 0) {
                            header
                            if let trip = model.trip {
                                ReturnToTripButton(destination: trip.destName) { model.showTrip() }
                                    .padding(.horizontal, CardSlice.margin)
                            }
                        }
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -12)))
                    }
                }
                .frame(maxWidth: .infinity)
                .animation(.easeOut(duration: 0.2), value: searching || !query.isEmpty)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.34), value: pulledTicket != nil)
                .background(Theme.canvas, ignoresSafeAreaEdges: .top)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Group {
                    if let route = pulledRoute {
                        startBar(route)
                            .allowsHitTesting(!turningPage)
                            .accessibilityHidden(turningPage)
                    } else {
                        bottomBar
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.34), value: pulledTicket != nil)
            }
            .onChange(of: searchFocused) { _, focused in
                if focused { searching = true }
            }
            .onChange(of: searching) { _, now in
                if now != searchFocused { searchFocused = now }
            }
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .search(.departure):
                    StationSearchView(title: "출발역", prompt: "출발역 이름 또는 초성") { station in
                        model.departure = station
                        model.departureIsAuto = false
                        // 도착역을 고르다가 출발역을 바꾸러 왔으면 도착역 고르기로 돌아간다.
                        stack.removeLast()
                    }
                case .search(.destination):
                    // 헤더를 눌러 들어온 길은 가장 짧게 둔다. 역을 고르면 출발 준비 시트를 거치지 않고 바로 안내를 시작한다.
                    StationSearchView(title: model.departure.map { "\($0)에서" } ?? "도착역", prompt: "도착역 이름 또는 초성", exclude: model.departure) { station in
                        stack = []
                        model.startTrip(to: station)
                    }
                    // 검색 칸이 열려 있는 동안에는 위쪽 막대가 가려지므로, 출발역을 바꾸는 단추를 결과 위에 따로 둔다.
                    .safeAreaInset(edge: .top, spacing: 0) {
                        HStack(spacing: 8) {
                            Text("\(model.departure ?? "")에서 출발")
                                .font(Theme.font(.subheadline).weight(.semibold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Button("출발역 변경") { stack.append(.search(.departure)) }
                                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(Theme.canvas)
                    }
                case .settings:
                    SettingsView()
                case .pass:
                    PassView()
                case .themes:
                    ThemePickerView()
                case .fonts:
                    FontPickerView()
                case .apiKey:
                    APIKeyView()
                case .map:
                    NetworkMapView { station in
                        stack.removeLast()
                        prepare(station)
                    }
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
        .accessibilityHidden(heldFavorite != nil)
        .overlay(alignment: .bottom) {
            // 시스템 대화상자가 닫히기를 기다리지 않고 바깥을 누른 순간 승차권도 함께 내려놓는다.
            if let route = heldFavorite {
                Theme.canvas.opacity(0.42)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { dismissTicketMenu() }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                ticketMenu(route)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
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
        .onChange(of: model.departure) { previous, station in
            nearbyChanged = previous != nil && station != nil && model.departureIsAuto && model.trip == nil
        }
        .task(id: nearbyChanged) {
            if nearbyChanged {
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { nearbyChanged = false }
            }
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
        .alert("진행 중인 안내를 끝내고 새로 출발할까요?", isPresented: Binding(
            get: { model.replacement != nil }, set: { _ in }), presenting: model.replacement) { next in
            Button("새 안내 시작", role: .destructive) {
                model.startTrip(to: next.destination, autoPick: next.autoPick, card: next.card, confirmed: true)
            }
            Button("취소", role: .cancel) {
                model.replacement = nil
                model.simpleNextTrip = false
                model.via = nil
            }
        } message: { next in
            Text("새 도착역은 \(next.destination)입니다.")
        }
        .onChange(of: model.showingTrip) { _, showing in
            if showing { stack = [] }
        }
        .fullScreenCover(isPresented: Binding(get: { model.showingTrip }, set: { _ in }), onDismiss: { tripSource = nil }) {
            Group {
                if let tripSource, !reduceMotion {
                    TripCover().zoomsFrom(tripSource, in: favoriteSpace)
                } else {
                    TripCover()
                }
            }
            .interactiveDismissDisabled()
            .preferredColorScheme(model.settings.colorScheme)
        }
    }

    private func dismissTicketMenu() {
        withAnimation(reduceMotion ? nil : .timingCurve(0.18, 0.82, 0.32, 1, duration: 0.15)) {
            heldFavorite = nil
        }
    }

    private func ticketMenu(_ route: FavoriteRoute) -> some View {
        VStack(spacing: 12) {
            Text(route.title)
                .font(Theme.font(.headline).weight(.semibold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Button {
                dismissTicketMenu()
                editingFavorite = route
            } label: {
                Label("편집", systemImage: "pencil").frame(maxWidth: .infinity)
            }
            Button(role: .destructive) {
                dismissTicketMenu()
                remove(route)
            } label: {
                Label("즐겨찾기에서 빼기", systemImage: "trash").frame(maxWidth: .infinity)
            }
            Button(role: .cancel) { dismissTicketMenu() } label: {
                Text("취소").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(kind: .primary))
        }
        .buttonStyle(PillButtonStyle(kind: .secondary))
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radiusLarge))
        .cardShadow()
        .frame(maxWidth: 420)
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { dismissTicketMenu() }
    }

    private var home: some View {
        List {
            // 경고는 놓치지 않게 맨 위에 둔다.
            if model.quotaExceededToday {
                Section {
                    CardRows(color: Theme.blockAlert, outlined: Theme.spec.blocksFollowScheme) {
                        DisclosureGroup(isExpanded: $quotaExpanded) {
                            Text("하루 \(SeoulTrainService.dailyQuota.formatted())회 한도에 도달했습니다. 내일부터 다시 조회할 수 있어요.")
                                .font(Theme.font(.footnote))
                        } label: {
                            Label("오늘 조회 마감 · 간편 알림 가능", systemImage: "exclamationmark.triangle.fill")
                                .font(Theme.font(.subheadline).weight(.semibold))
                        }
                        .onBlock()
                        .tint(Theme.onBlock)
                    }
                }
            }

            let stacked = tickets
            if !stacked.isEmpty {
                // 즐겨찾기 경로를 승차권으로 겹쳐 둔다.
                // 줄로 늘어놓으면 출발과 도착이 작아져 한눈에 읽히지 않으므로, 장마다 큰 역 이름이 보이는 윗부분을 내민다.
                Section {
                    VStack(spacing: 14) {
                        // 길게 눌렀을 때 시스템의 메뉴를 쓰지 않는다. 목록 안에서는 메뉴가 장 하나가 아니라 묶음이 든 줄을 통째로 들어 올린다.
                        TicketStack(routes: stacked, pulled: pulledTicket, turningPage: $turningPage, onPull: { id in
                            if let id { pulledTicket = id } else { closeTicket() }
                        }, onHold: { id in
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                                heldFavorite = model.favorites.first { $0.id == id }
                            }
                        }, held: heldFavorite?.id, favoriteSpace: favoriteSpace) { route in
                            TicketView(route: route, option: model.previewRoute(for: route), now: now,
                                       here: startsHere(route), summaryOnly: pulledTicket == nil && route.id != stacked.last?.id && route.id != heldFavorite?.id)
                        }
                        .zIndex(1)

                        if let route = pulledRoute {
                            // 꺼낸 승차권 아래에 떠나기 전에 정할 것을 모아 보인다.
                            TicketDetail(route: route)
                                .animation(reduceMotion ? nil : .easeInOut(duration: turningPage ? 0.20 : 0.30)) { content in
                                    content.opacity(turningPage ? 0 : 1)
                                }
                                .allowsHitTesting(!turningPage)
                                .transition(.opacity)
                        } else {
                            HStack(spacing: 12) {
                                Spacer(minLength: 8)
                                Button {
                                    editingFavorite = FavoriteRoute(from: "", to: "")
                                } label: {
                                    Image(systemName: "plus")
                                }
                                .buttonStyle(CircleIconButtonStyle(size: 44))
                                .accessibilityLabel("즐겨찾기에 경로 추가")
                            }
                            .padding(.leading, CardSlice.padding)
                        }
                    }
                    .animation(reduceMotion ? nil : (pulledTicket == nil ? TicketMotion.close : TicketMotion.open), value: pulledTicket != nil)
                    .padding(.horizontal, -CardSlice.overhang)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else {
                // 즐겨찾기가 아직 없으면 승차권 자리에 경로를 넣는 길을 둔다.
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

            // 승차권을 꺼낸 동안에는 그 한 장에만 눈이 가게 나머지를 치운다.
            if !model.recents.isEmpty && pulledRoute == nil {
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
                        Text("최근 목적지").eyebrow()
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

            if let notice = dataNotice, pulledRoute == nil {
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
        // 헤더 바로 아래에서 승차권이 시작하게 위쪽 여백을 줄인다.
        .contentMargins(.top, 8, for: .scrollContent)
    }

    // MARK: - 헤더

    /// 홈 맨 위의 헤더: "강남에서". 어디서 떠나는지를 큰 글씨로 적고, 누르면 도착역을 골라 바로 떠난다.
    /// 출발역은 도착역을 고르는 화면에서 바꾼다. 출발역이 아직 없으면 출발역부터 고른다.
    /// 아래 검색 칸의 "어디로 갈까요?"와 이어 읽혀서, 출발과 도착을 따로 묻는 카드가 없어도 된다.
    private var header: some View {
        let lines = model.departure.map(StationDirectory.lines(of:)) ?? []
        return HStack(alignment: .bottom, spacing: 8) {
            Button {
                stack.append(.search(model.departure == nil ? .departure : .destination))
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.departure == nil ? "출발역" : nearbyChanged ? "가까운 역으로 변경했어요" : model.departureIsAuto ? "가까운 역" : "출발역").eyebrow()
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        // 역 이름만 굵게 해서 굵기로 눈에 띄게 한다.
                        Group {
                            if let departure = model.departure {
                                Text(departure).fontWeight(.bold) + Text("에서").fontWeight(Theme.detailWeight)
                            } else {
                                Text("어디서 떠나나요?").fontWeight(Theme.detailWeight)
                            }
                        }
                        .font(Theme.font(.title))
                        .tracking(-0.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        Image(systemName: model.departure == nil ? "chevron.down" : "chevron.right")
                            .font(Theme.font(.footnote).weight(.semibold))
                            .accessibilityHidden(true)
                        HStack(spacing: 4) {
                            ForEach(lines.prefix(3)) { LineBadge(line: $0, compact: true) }
                        }
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                    }
                }
                .foregroundStyle(Theme.ink)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.22), value: model.departure)
                .animation(.easeOut(duration: 0.2), value: nearbyChanged)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.departure.map { "출발역 \($0)" + (model.departureIsAuto ? ", 가까운 역" : "") } ?? "출발역을 정해 주세요")
            .accessibilityHint(model.departure == nil ? "출발역을 고릅니다" : "도착역을 골라 바로 안내를 시작합니다")
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            Button {
                Task { await model.detectDeparture(userInitiated: true) }
            } label: {
                if model.isLocating {
                    ProgressView()
                } else {
                    Image(systemName: "scope")
                }
            }
            .buttonStyle(CircleIconButtonStyle(size: 44))
            .disabled(model.isLocating)
            .accessibilityLabel("현재 위치에서 가까운 역을 출발역으로")

            NavigationLink(value: Screen.settings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(CircleIconButtonStyle(size: 44))
            .accessibilityLabel("설정")
        }
        .padding(.leading, CardSlice.margin + CardSlice.padding)
        .padding(.trailing, CardSlice.margin)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    /// 승차권 관리는 한 메뉴에 모아 둔다.
    private func ticketBar(_ route: FavoriteRoute) -> some View {
        HStack(spacing: 8) {
            Button { closeTicket() } label: { Image(systemName: "xmark") }
                .accessibilityLabel("닫기")
            // 몇 번째 장인지 대신 어느 승차권인지를 이름으로 알린다.
            Text(route.label)
                .font(Theme.font(.headline))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Menu {
                Button("편집", systemImage: "pencil") { editingFavorite = route }
                Button("즐겨찾기에서 빼기", systemImage: "trash", role: .destructive) { removingFavorite = route }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("승차권 관리")
        }
        .buttonStyle(CircleIconButtonStyle(size: 44))
        .padding(.horizontal, CardSlice.margin)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .confirmationDialog("\(route.title) 경로를 즐겨찾기에서 뺄까요?", isPresented: Binding(
            get: { removingFavorite != nil }, set: { if !$0 { removingFavorite = nil } }), titleVisibility: .visible) {
            Button("즐겨찾기에서 빼기", role: .destructive) {
                if let removing = removingFavorite { remove(removing) }
            }
            Button("취소", role: .cancel) {}
        }
    }

    /// 즐겨찾기에서 뺀다. 꺼내 놓은 장이었으면 남은 장들을 다시 겹쳐 둔다.
    private func remove(_ route: FavoriteRoute) {
        if pulledTicket == route.id { closeTicket() }
        model.deleteFavorite(route)
    }

    /// 승차권을 꺼낸 동안 검색 칸 자리에 두는 출발 버튼. 내용이 길어도 늘 손 닿는 아래쪽에 있다.
    private func startBar(_ route: FavoriteRoute) -> some View {
        let here = startsHere(route)
        return Button {
            model.startFavorite(route, autoPick: true)
            if model.showingTrip || model.replacement != nil {
                if model.showingTrip { tripSource = route.id }
                // 안내가 끝나 돌아왔을 때는 승차권이 다시 겹쳐져 있게 한다.
                pulledTicket = nil
            }
        } label: {
            Text(here ? "이 경로로 출발" : "\(route.from)에서 출발")
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: .primary, feedback: .impact(weight: .heavy)))
        .disabled(model.previewRoute(for: route) == nil)
        .accessibilityHint("이 경로로 안내를 시작합니다")
        .padding(.horizontal, CardSlice.margin)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.canvas)
    }

    /// 화면 아래의 막대: 도착역 검색 칸과, 그 옆의 노선도·내 경로 단추.
    /// 검색하는 동안에는 단추 자리에 취소를 두어 검색 칸을 넓게 쓴다.
    private var bottomBar: some View {
        let active = searching || !query.isEmpty
        return HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .accessibilityHidden(true)
                TextField("어디로 갈까요?", text: $query, prompt: Text("어디로 갈까요?").foregroundColor(Theme.ink))
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("검색어 지우기")
                }
            }
            .font(Theme.font(.body))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(Theme.row, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))

            if active {
                Button("취소") {
                    query = ""
                    searching = false
                    searchFocused = false
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                .transition(.opacity)
            } else {
                Group {
                    NavigationLink(value: Screen.map) {
                        Image(systemName: "map")
                    }
                    .accessibilityLabel("노선도")
                    // 탑승 기록과 즐겨찾기 경로를 모아 둔 화면으로 간다.
                    NavigationLink(value: Screen.pass) {
                        Image(systemName: "star.fill")
                    }
                    .accessibilityLabel("내 경로")
                }
                .buttonStyle(CircleIconButtonStyle(size: 48))
                .transition(.opacity)
            }
        }
        .padding(.horizontal, CardSlice.margin)
        .padding(.top, 10)
        .padding(.bottom, 8)
        // 단추가 카드의 글씨 위에 겹쳐 떠 있지 않게, 바탕을 깐 띠 위에 놓는다.
        .background(Theme.canvas)
        .animation(reduceMotion ? nil : .snappy, value: active)
    }

    private var dataNotice: String? {
        if model.settings.keyLooksWrong { return "개인 API 키에 쓸 수 없는 글자가 있습니다. 설정에서 확인해 주세요." }
        if !model.settings.usesSampleKey { return nil }
        return "샘플 키로는 노선당 5대만 표시됩니다. 개인 키 설정하기"
    }
}

struct ReturnToTripButton: View {
    let destination: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                Text("안내로 돌아가기 · \(destination)").fixedSize()
                Text("안내로 돌아가기").lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(PillButtonStyle(kind: .primary, compact: true))
        .accessibilityLabel("\(destination) 안내로 돌아가기")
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
