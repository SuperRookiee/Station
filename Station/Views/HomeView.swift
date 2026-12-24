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
            CardScreen {
                VStack(alignment: .leading, spacing: 12) {
                    Text("어디로 가시나요?")
                        .font(.title.bold())
                        .padding(.horizontal, 4)
                        .accessibilityAddTraits(.isHeader)
                    routeCard
                    if model.departure == nil {
                        Text("처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                }

                CardGroup("출퇴근") {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Commute.Kind.allCases) { kind in
                            commuteCard(kind)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }

                CardGroup("자주 가는 도착역", footer: model.favorites.isEmpty ? nil : "누르면 바로 안내를 시작하고, 길게 누르면 뺄 수 있습니다.") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(model.favorites, id: \.self) { station in
                                Button {
                                    model.startTrip(to: station)
                                } label: {
                                    StationTile(name: station)
                                }
                                .buttonStyle(.plain)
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
                                VStack(spacing: 6) {
                                    Image(systemName: "plus")
                                        .font(.headline)
                                    Text(model.favorites.isEmpty ? "역 추가" : "추가")
                                        .font(.caption.weight(.medium))
                                }
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 72, maxHeight: .infinity)
                                .padding(.vertical, 12)
                                .background {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                                }
                                .contentShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("자주 가는 도착역 추가")
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .scrollClipDisabled()
                }

                CardGroup(title: "최근 도착역",
                          footer: model.recents.isEmpty ? nil : "길게 누르면 지우거나 자주 가는 도착역에 넣을 수 있습니다.") {
                    if !model.recents.isEmpty {
                        Button("모두 지우기") { model.clearRecents() }
                            .font(.footnote)
                    }
                } content: {
                    if model.recents.isEmpty {
                        Card {
                            Label("안내를 시작하면 도착역이 여기에 남습니다.", systemImage: "clock.arrow.circlepath")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    VStack(spacing: 8) {
                        ForEach(model.recents, id: \.self) { station in
                            Button {
                                model.startTrip(to: station)
                            } label: {
                                StationCard(name: station, icon: "clock.arrow.circlepath")
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(model.isFavorite(station) ? "자주 가는 도착역에서 빼기" : "자주 가는 도착역에 넣기",
                                       systemImage: model.isFavorite(station) ? "star.slash" : "star") {
                                    model.toggleFavorite(station)
                                }
                                Button("최근 도착역에서 지우기", systemImage: "trash", role: .destructive) {
                                    model.removeRecent(station)
                                }
                            }
                            .accessibilityHint("이 역까지 안내를 시작합니다")
                        }
                    }
                }

                if let notice = dataNotice {
                    NavigationLink(value: Screen.settings) {
                        Card(padding: 14) {
                            HStack(spacing: 12) {
                                IconBubble(systemName: "info", color: .orange)
                                Text(notice)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                Chevron()
                            }
                        }
                    }
                    .buttonStyle(.plain)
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
        Card(padding: 0) {
            VStack(spacing: 0) {
                NavigationLink(value: Screen.search(.departure)) {
                    HStack(spacing: 12) {
                        RouteDot(filled: false, color: model.departure.flatMap { StationDirectory.lines(of: $0).first?.color })
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.departure != nil && model.departureIsAuto ? "출발 · 현재 위치에서 가까운 역" : "출발")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(model.departure ?? "출발역을 정해 주세요")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(model.departure == nil ? Color.accentColor : Color.primary)
                        }
                        Spacer(minLength: 8)
                        if let departure = model.departure {
                            HStack(spacing: 4) {
                                ForEach(StationDirectory.lines(of: departure).prefix(3)) { LineBadge(line: $0) }
                            }
                        }
                        Chevron()
                    }
                    .padding(16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    Task { await model.detectDeparture(userInitiated: true) }
                } label: {
                    HStack(spacing: 6) {
                        if model.isLocating {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "location.fill")
                        }
                        Text("현재 위치에서 가까운 역으로")
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .disabled(model.isLocating)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 44)
                .padding(.bottom, 12)

                NavigationLink(value: Screen.search(.destination)) {
                    HStack(spacing: 12) {
                        RouteDot(filled: true)
                        Text("도착역 검색")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "magnifyingglass")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 15)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("도착역 검색")
            }
        }
    }

    /// 출근·퇴근 카드. 등록돼 있으면 누를 때 바로 안내를 시작하고, 오른쪽 위 버튼으로 고친다.
    @ViewBuilder
    private func commuteCard(_ kind: Commute.Kind) -> some View {
        if let commute = model.commute(kind) {
            Button {
                model.startCommute(kind)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        IconBubble(systemName: kind.icon)
                        Text(kind.title)
                            .font(.subheadline.weight(.semibold))
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        commuteStop(commute.from, filled: false)
                        commuteStop(commute.to, filled: true)
                    }
                    if let alarm = commute.alarmSummary {
                        Label(alarm, systemImage: "bell.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 20))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(kind.title), \(commute.from)에서 \(commute.to)")
            .accessibilityHint("이 경로로 안내를 시작합니다")
            .overlay(alignment: .topTrailing) {
                Button {
                    editingCommute = kind
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(4)
                .accessibilityLabel("\(kind.title) 경로 편집")
            }
        } else {
            Button {
                editingCommute = kind
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    IconBubble(systemName: kind.icon, color: .secondary)
                    Text("\(kind.title) 경로 등록")
                        .font(.subheadline.weight(.semibold))
                    Text("한 번 눌러 바로 안내받기")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(14)
                .background {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .contentShape(RoundedRectangle(cornerRadius: 20))
            }
            .buttonStyle(.plain)
        }
    }

    /// 출퇴근 카드 안의 역 한 줄. 점은 그 역의 노선 색이다.
    private func commuteStop(_ station: String, filled: Bool) -> some View {
        let color = StationDirectory.lines(of: station).first?.color ?? .gray
        return HStack(spacing: 8) {
            Circle()
                .fill(filled ? color : Color.clear)
                .stroke(color, lineWidth: 2.5)
                .frame(width: 11, height: 11)
            Text(station)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var dataNotice: String? {
        if model.settings.keyLooksWrong { return "인증키에 쓸 수 없는 글자가 있습니다. 설정에서 확인해 주세요." }
        if !model.settings.usesSampleKey { return nil }
        return "샘플 키를 쓰고 있어 노선당 열차가 5대까지만 보입니다. 설정에서 인증키를 넣으면 전체 열차가 보입니다."
    }
}

private struct RouteDot: View {
    let filled: Bool
    /// 역이 정해졌을 때 그 역의 노선 색
    var color: Color?

    var body: some View {
        let color = color ?? Color.accentColor
        Circle()
            .fill(filled ? color : Color.clear)
            .stroke(color, lineWidth: 2.5)
            .frame(width: 12, height: 12)
            .frame(width: 16)
            .accessibilityHidden(true)
    }
}

struct LineBadge: View {
    let line: SubwayLine
    /// 좁은 곳에 쓰는 작은 크기
    var compact = false

    var body: some View {
        let size: CGFloat = compact ? 20 : 26
        Text(line.badge)
            .font(compact ? .caption2.bold() : .caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, line.badge.count > 1 ? (compact ? 6 : 8) : 0)
            .frame(minWidth: size, minHeight: size)
            .background(line.badgeColor, in: Capsule())
            .accessibilityLabel(line.name)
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
                    StationCard(name: entry.name)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(.systemGroupedBackground))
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
