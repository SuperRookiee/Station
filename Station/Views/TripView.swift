import SwiftUI

struct TripView: View {
    let tracker: TripTracker
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var changingRoute = false
    @State private var confirmingEnd = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if model.notificationsDenied && tracker.phase != .arrived { notificationBanner }
                    hero
                    if tracker.phase == .arrived {
                        arrivedActions
                    } else {
                        if canChooseRoute { routeChooser }
                        if tracker.legs.count > 1 { legChips }
                        trainSection
                        StationTimeline(tracker: tracker)
                            .padding(.horizontal)
                        status
                    }
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("\(tracker.originName) → \(tracker.destName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if tracker.phase != .arrived {
                        Button("경로변경") { changingRoute = true }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if tracker.phase == .arrived {
                        Button("닫기") { model.endTrip() }
                    } else {
                        Button("안내종료") { confirmingEnd = true }
                    }
                }
            }
            .alert("안내를 끝낼까요?", isPresented: $confirmingEnd) {
                Button("안내 종료", role: .destructive) { model.endTrip() }
                Button("계속 안내받기", role: .cancel) {}
            } message: {
                Text("끝내면 하차 알림이 더 이상 울리지 않습니다.")
            }
            .sheet(isPresented: $changingRoute) {
                NavigationStack {
                    StationSearchView(title: "출발역 변경", prompt: "출발역 이름 또는 초성", exclude: tracker.destName) { station in
                        changingRoute = false
                        model.departure = station
                        model.startTrip(to: tracker.destName)
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("닫기") { changingRoute = false }
                        }
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if let banner = model.banner {
                BannerView(banner: banner, color: tracker.leg.line.color) { model.dismissBanner() }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(banner.id)
            }
        }
        .animation(.spring(duration: 0.35), value: model.banner)
        .sensoryFeedback(trigger: tracker.phase) { _, new in
            switch new {
            case .arrived: .success
            case .riding(0): .warning
            case .lost: .error
            case .riding: .impact(weight: .light)
            default: nil
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // 앱을 내려 둔 동안에는 위치 확인이 멈추므로, 돌아오면 바로 다시 확인한다.
            guard phase == .active else { return }
            if tracker.phase != .arrived { tracker.start() }
            Task { await model.refreshNotificationStatus() }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = model.settings.keepAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: - 맨 위 카드

    private var hero: some View {
        let color = tracker.leg.line.color
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                heroBadge
                VStack(alignment: .leading, spacing: 4) {
                    Text(tracker.headline)
                        .font(.title3.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Text(tracker.subheadline)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            if tracker.phase != .arrived {
                ProgressView(value: tracker.progress)
                    .tint(color)
                    .accessibilityLabel("전체 경로 진행")
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("도착 예상")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(clock(tracker.secondsToFinal))
                            .font(.headline)
                            .monospacedDigit()
                    }
                    Spacer()
                    if !tracker.isLastLeg {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(tracker.leg.destName) 환승")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(clock(tracker.secondsToLegEnd))
                                .font(.subheadline)
                                .monospacedDigit()
                        }
                    } else {
                        Text("약 \(minutes(tracker.secondsToFinal))분 남음")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)

                if let door = tracker.fastTransferDoor {
                    HStack(spacing: 8) {
                        Image(systemName: "figure.walk.motion")
                            .foregroundStyle(color)
                        Text("빠른 환승")
                            .foregroundStyle(.secondary)
                        Text(door)
                            .font(.subheadline.bold())
                            .monospacedDigit()
                        Text("(\(FastTransfer.describe(door)))")
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .font(.footnote)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(tracker.leg.destName)역 빠른 환승은 \(FastTransfer.describe(door))")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal)
        .animation(.default, value: tracker.phase)
    }

    /// 남은 정거장 수를 크게 보여 주는 원. 열차를 고르기 전이나 끝난 뒤에는 아이콘을 넣는다.
    private var heroBadge: some View {
        let color = tracker.phase == .arrived ? Color.green : tracker.leg.line.color
        return ZStack {
            Circle().fill(color.opacity(0.16))
            switch tracker.phase {
            case .riding(let n) where n > 0:
                VStack(spacing: -2) {
                    Text("\(n)")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text("정거장")
                        .font(.caption2.weight(.semibold))
                }
            case .riding:
                Image(systemName: tracker.isLastLeg ? "figure.walk.departure" : "arrow.triangle.swap").font(.title)
            case .waiting:
                Image(systemName: "tram.fill").font(.title)
            case .arrived:
                Image(systemName: "checkmark").font(.title.bold())
            case .lost:
                Image(systemName: "questionmark").font(.title.bold())
            case .choosing:
                Image(systemName: "hand.tap.fill").font(.title)
            }
        }
        .foregroundStyle(color)
        .frame(width: 68, height: 68)
        .accessibilityHidden(true)
    }

    private func clock(_ seconds: TimeInterval) -> String {
        Date().addingTimeInterval(seconds).formatted(date: .omitted, time: .shortened)
    }

    private func minutes(_ seconds: TimeInterval) -> Int { max(1, Int((seconds / 60).rounded())) }

    // MARK: - 그 아래

    private var notificationBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.slash.fill")
                .foregroundStyle(.orange)
            Text("알림이 꺼져 있어 하차 알림이 울리지 않습니다.")
                .font(.footnote)
            Spacer(minLength: 0)
            Button("켜기") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .font(.footnote.bold())
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        .padding(12)
        .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal)
    }

    /// 구간별 칩. 지금 가고 있는 구간만 진하게 보인다.
    /// 첫 열차를 타기 전까지만 경로를 바꿀 수 있다.
    private var canChooseRoute: Bool {
        model.routeOptions.count > 1 && tracker.legIndex == 0 && !tracker.boarded
    }

    private var routeChooser: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ForEach(model.routeOptions) { option in
                    let selected = option.kind == model.routeKind
                    Button {
                        model.chooseRoute(option.kind)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                                Text(option.kind.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                            Text("약 \(minutes(option.seconds))분 · \(option.transfers == 0 ? "환승 없음" : "환승 \(option.transfers)회")")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(option.kind.title), 약 \(minutes(option.seconds))분, \(option.transfers == 0 ? "환승 없음" : "환승 \(option.transfers)회")")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Text("열차를 기다리는 시간은 뺀 값입니다. 고른 기준은 다음 안내에도 적용됩니다.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal)
    }

    private var legChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(tracker.legs.enumerated()), id: \.offset) { index, leg in
                    let current = index == tracker.legIndex
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.caption2.bold())
                            .foregroundStyle(.tertiary)
                    }
                    HStack(spacing: 6) {
                        LineBadge(line: leg.line)
                        Text("\(leg.boardName) → \(leg.destName)")
                            .font(.footnote.weight(current ? .bold : .regular))
                        if index < tracker.legIndex {
                            Image(systemName: "checkmark")
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.leading, 4)
                    .padding(.trailing, 12)
                    .padding(.vertical, 4)
                    .background(current ? leg.line.color.opacity(0.2) : Color(.secondarySystemGroupedBackground), in: Capsule())
                    .opacity(index < tracker.legIndex ? 0.6 : 1)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(leg.line.name) \(leg.boardName)에서 \(leg.destName)까지\(current ? ", 지금 구간" : "")")
                }
            }
            .padding(.horizontal)
        }
    }

    @ViewBuilder
    private var trainSection: some View {
        let line = tracker.leg.line
        VStack(alignment: .leading, spacing: 10) {
            switch tracker.phase {
            case .choosing, .lost:
                Text("\(tracker.leg.boardName)역으로 오는 \(line.name) \(line.label(increasing: tracker.leg.increasing, from: tracker.leg.board)) 열차")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 4)
                if tracker.candidates.isEmpty {
                    HStack(spacing: 10) {
                        if tracker.lastUpdated == nil && tracker.errorMessage == nil { ProgressView() }
                        Text(emptyCandidatesText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                }
                ForEach(tracker.candidates) { candidate in
                    Button {
                        tracker.selectTrain(candidate.id)
                    } label: {
                        candidateRow(candidate)
                    }
                    .buttonStyle(.plain)
                }
            case .arrived:
                EmptyView()
            default:
                if let train = tracker.train {
                    HStack(spacing: 12) {
                        Image(systemName: "tram.fill")
                            .foregroundStyle(line.color)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("\(train.terminus)행")
                                    .font(.callout.weight(.semibold))
                                if train.isExpress { Tag(text: train.isLimited ? "특급" : "급행", color: .red) }
                                if train.isLast { Tag(text: "막차", color: .purple) }
                                if tracker.expressNeedsCheck { Tag(text: "정차 확인", color: .orange) }
                            }
                            Text("\(line.stations[train.stationIndex]) \(train.status.text) · 열차번호 \(train.id)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("다른 열차") { tracker.clearTrain() }
                            .font(.footnote.weight(.medium))
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    private var emptyCandidatesText: String {
        if tracker.lastUpdated == nil { return tracker.errorMessage == nil ? "열차 위치를 불러오는 중…" : "열차 위치를 아직 받지 못했습니다." }
        if model.settings.usesSampleKey {
            return "지금 보이는 열차가 없습니다. 샘플 키로는 노선당 5대만 보여서 그럴 수 있습니다. 잠시 뒤 다시 확인합니다."
        }
        return "지금 보이는 열차가 없습니다. 잠시 뒤 자동으로 다시 확인합니다."
    }

    private func candidateRow(_ candidate: Candidate) -> some View {
        let line = tracker.leg.line, train = candidate.train
        let wait = line.seconds(from: train.stationIndex, to: tracker.leg.board, increasing: tracker.leg.increasing, by: train)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(candidate.stops == 0 ? "곧 도착" : "\(candidate.stops)정거장 전")
                        .font(.headline)
                    if train.isExpress { Tag(text: train.isLimited ? "특급" : "급행", color: .red) }
                    if train.isLast { Tag(text: "막차", color: .purple) }
                    if !candidate.express.isReliable { Tag(text: "정차 확인", color: .orange) }
                }
                Text("\(train.terminus)행 · \(line.stations[train.stationIndex]) \(train.status.text)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if !candidate.express.isReliable {
                    Text("\(tracker.leg.destName)역에 서는 급행인지 확인하고 타세요.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            if candidate.stops > 0 {
                Text("약 \(minutes(wait))분")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(line.color)
                    .monospacedDigit()
            }
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("이 열차로 안내를 시작합니다")
    }

    private var status: some View {
        VStack(spacing: 10) {
            if let message = tracker.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.leading)
            } else if let age = tracker.dataAge, age >= 120 {
                Label("열차 위치가 \(Int(age / 60))분 전 정보입니다. 실제 위치는 더 앞일 수 있습니다.", systemImage: "clock.badge.exclamationmark")
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 6) {
                if let updated = tracker.lastUpdated {
                    Text("실시간 · \(updated.formatted(date: .omitted, time: .standard)) 갱신")
                        .foregroundStyle(.secondary)
                }
                Button {
                    tracker.start()
                } label: {
                    if tracker.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(!tracker.canRefreshManually)
                .accessibilityLabel("지금 다시 확인")
            }

            Text("도착 예상 시각은 역 사이 평균 운행 시간으로 어림한 값입니다.")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            favoriteButton
                .padding(.top, 4)
        }
        .font(.footnote)
        .padding(.horizontal)
    }

    private var favoriteButton: some View {
        Button {
            model.toggleFavorite(tracker.destName)
        } label: {
            let saved = model.isFavorite(tracker.destName)
            Label(saved ? "자주 가는 도착역에서 빼기" : "자주 가는 도착역에 추가", systemImage: saved ? "star.fill" : "star")
        }
        .font(.footnote)
    }

    private var arrivedActions: some View {
        VStack(spacing: 14) {
            Button {
                model.endTrip()
            } label: {
                Text("닫기")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
            favoriteButton
        }
    }
}

/// 앱이 열려 있을 때 시스템 배너 대신 띄우는 알림. 앱의 화면 모드(다크·라이트)를 따른다.
private struct BannerView: View {
    let banner: InAppBanner
    let color: Color
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.fill")
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(color, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(banner.title)
                    .font(.subheadline.bold())
                Text(banner.body)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color(.separator).opacity(0.6)))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: dismiss)
        .gesture(DragGesture(minimumDistance: 10).onEnded { if $0.translation.height < 0 { dismiss() } })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityHint("눌러서 닫기")
    }
}

struct Tag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color, in: Capsule())
    }
}

/// 현재 구간의 역을 위에서 아래로, 역마다 노선 색 카드 한 장으로 늘어놓은 목록.
struct StationTimeline: View {
    let tracker: TripTracker
    /// 지나온 역이 많으면 접어 두고, 누르면 펼친다.
    @State private var showsPassed = false

    var body: some View {
        let strip = tracker.strip, leg = tracker.leg, line = leg.line
        let trainPosition = tracker.train.flatMap { strip.firstIndex(of: $0.stationIndex) }
        let passed = trainPosition ?? 0
        let collapsible = passed >= 3
        let first = collapsible && !showsPassed ? passed : 0

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                LineBadge(line: line)
                Text("\(leg.boardName) → \(leg.destName)")
                    .font(.subheadline.bold())
                Spacer(minLength: 4)
                Text("\(leg.stops)정거장")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)

            if collapsible {
                Button {
                    withAnimation { showsPassed.toggle() }
                } label: {
                    Label(showsPassed ? "지나온 역 접기" : "지나온 역 \(passed)개 보기", systemImage: showsPassed ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                ForEach(Array(strip.enumerated()).dropFirst(first), id: \.element) { position, stationIndex in
                    TimelineRow(
                        name: line.stations[stationIndex],
                        line: line,
                        isPassed: trainPosition.map { position < $0 } ?? false,
                        trainHasReached: trainPosition.map { position <= $0 } ?? false,
                        mark: stationIndex == leg.dest ? (tracker.isLastLeg ? "하차" : "환승")
                            : stationIndex == leg.board ? "승차" : nil,
                        isFirst: position == first,
                        isLast: position == strip.count - 1,
                        trainStatus: position == trainPosition ? tracker.train?.status : nil)
                }
            }
        }
        .id(tracker.legIndex)
    }

    private var accessibilitySummary: String {
        let leg = tracker.leg
        let position = tracker.train.map { "열차는 \(leg.line.stations[$0.stationIndex]) \($0.status.text)" } ?? "열차를 아직 고르지 않음"
        return "\(leg.line.name) \(leg.boardName)에서 \(leg.destName)까지 \(leg.stops)정거장. \(position)"
    }
}

/// 역 카드 한 장과, 그 왼쪽에 이어지는 노선 선.
private struct TimelineRow: View {
    let name: String
    let line: SubwayLine
    /// 열차가 이미 지나간 역
    let isPassed: Bool
    /// 열차가 이 역까지 왔는지 (이 역 위쪽 선을 지나온 색으로 칠한다)
    let trainHasReached: Bool
    let mark: String?
    let isFirst: Bool
    let isLast: Bool
    let trainStatus: Train.Status?

    private static let railWidth: CGFloat = 34
    private static let passedColor = Color.gray.opacity(0.4)

    /// 이 역에서 갈아탈 수 있는 다른 노선
    private var transfers: [SubwayLine] {
        StationDirectory.lines(of: name).filter { $0.name != line.name }
    }

    var body: some View {
        card
            .padding(.vertical, 3)
            .padding(.leading, Self.railWidth + 6)
            .background(alignment: .leading) { rail.frame(width: Self.railWidth) }
            // 열차 표시가 역 사이로 삐져나가도 옆 줄의 선에 가리지 않게 한다.
            .zIndex(trainStatus == nil ? 0 : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    private var card: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(mark != nil ? .headline : .subheadline.weight(.medium))
                    .foregroundStyle(isPassed ? .secondary : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let trainStatus {
                    Text("열차 \(trainStatus.text)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(line.color)
                }
            }
            Spacer(minLength: 6)
            ForEach(transfers) { LineBadge(line: $0, compact: true) }
            if let mark { Tag(text: mark, color: isPassed ? .gray : line.badgeColor) }
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .padding(.vertical, mark != nil || trainStatus != nil ? 13 : 10)
        .background(StationCardBackground(lines: [line] + transfers, tint: mark != nil || trainStatus != nil ? 0.24 : 0.07, cornerRadius: 12))
        .overlay {
            if trainStatus != nil {
                RoundedRectangle(cornerRadius: 12).strokeBorder(line.color, lineWidth: 1.5)
            }
        }
        .opacity(isPassed ? 0.55 : 1)
    }

    /// 역 점을 잇는 선. 맨 위와 맨 아래 역에서는 점에서 끊는다. 열차가 있는 역에는 열차 표시를 얹는다.
    private var rail: some View {
        ZStack {
            VStack(spacing: 0) {
                Rectangle().fill(isFirst ? Color.clear : (trainHasReached ? Self.passedColor : line.color))
                Rectangle().fill(isLast ? Color.clear : (isPassed ? Self.passedColor : line.color))
            }
            .frame(width: 5)
            Circle()
                .fill(mark != nil && !isPassed ? AnyShapeStyle(line.color) : AnyShapeStyle(Color(.systemGroupedBackground)))
                .stroke(isPassed ? Color.gray : line.color, lineWidth: 3)
                .frame(width: mark != nil ? 18 : 12, height: mark != nil ? 18 : 12)
            if let trainStatus {
                Image(systemName: "tram.fill")
                    .font(.footnote.bold())
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(line.badgeColor, in: Circle())
                    .overlay { Circle().strokeBorder(Color(.systemGroupedBackground), lineWidth: 2) }
                    .offset(y: trainStatus == .approaching ? -25 : trainStatus == .departed ? 25 : 0)
                    .animation(.easeInOut, value: trainStatus)
            }
        }
    }

    private var accessibilityText: String {
        var parts = [name]
        if let mark { parts.append("\(mark)역") }
        if let trainStatus { parts.append("열차 \(trainStatus.text)") }
        if isPassed { parts.append("지나옴") }
        if !transfers.isEmpty { parts.append("갈아타는 노선 " + transfers.map(\.name).joined(separator: ", ")) }
        return parts.joined(separator: ", ")
    }
}
