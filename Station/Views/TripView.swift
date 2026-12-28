import SwiftUI

struct TripView: View {
    let tracker: TripTracker
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var changing: RouteChange?
    @State private var confirmingEnd = false
    /// 승차역으로 오는 열차를 전부 펼쳐 보는지. 평소에는 먼저 올 것만 보인다.
    @State private var showsAllTrains = false
    /// 덜 쓰는 기능을 모아 둔 시트를 올렸는지
    @State private var showsMore = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 고른 열차의 줄이 ‘타고 있는 열차’ 카드로 이어지며 바뀌게 묶는 이름 공간
    @Namespace private var trainSpace
    /// 접어 두었을 때 보이는 열차 수
    private static let shownTrains = 2

    /// 화면의 단계. 한 화면에 모든 것을 늘어놓지 않고, 단계마다 그때 필요한 것만 놓는다.
    /// 화면은 그대로 두고 카드만 나타나고 사라지며 바뀌므로 다른 화면으로 넘어간 느낌이 들지 않는다.
    enum Stage: Equatable {
        /// 탈 열차를 고르는 중: 경로 기준, 노선 그림, 오는 열차 목록
        case picking
        /// 열차를 골랐거나 타고 있다: 고른 열차, 노선 그림
        case onTrain
        /// 간편 알림: 열차를 조회하지 않으므로 남은 시간과 출발 단추만
        case simple
        case arrived
    }

    static func stage(phase: TripTracker.Phase, simple: Bool, hasTrain: Bool) -> Stage {
        if phase == .arrived { return .arrived }
        if simple { return .simple }
        return hasTrain ? .onTrain : .picking
    }

    private var stage: Stage {
        Self.stage(phase: tracker.phase, simple: tracker.simple, hasTrain: tracker.trainNo != nil && tracker.train != nil)
    }

    /// 단계가 바뀔 때의 움직임. 움직임 줄이기를 켰으면 흐려지며 바뀌기만 한다.
    private var stageAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.12)
    }

    /// 카드가 새로 놓일 때: 살짝 아래에서 떠오르며 나타나고, 사라질 때는 제자리에서 흐려진다.
    private var rise: AnyTransition {
        reduceMotion ? .opacity
            : .asymmetric(insertion: .opacity.combined(with: .offset(y: 14)).combined(with: .scale(scale: 0.97, anchor: .top)),
                          removal: .opacity)
    }

    /// 안내 중에 바꿀 수 있는 것
    private enum RouteChange: String, Identifiable {
        case departure, via, destination
        var id: String { rawValue }

        var title: String {
            switch self {
            case .departure: "출발역 변경"
            case .via: "경유역"
            case .destination: "도착역 변경"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                // 경로를 바꾸면 안내가 새것으로 바뀐다. 경로를 고르는 단추는 제자리에 두고,
                // 그 위아래의 내용만 옛것이 흐려지며 새것으로 바뀌게 한다.
                VStack(spacing: 20) {
                    VStack(spacing: 20) {
                        if tracker.quotaExceeded && tracker.phase != .arrived { quotaBanner }
                        if model.notificationsDenied && tracker.phase != .arrived { notificationBanner }
                        ticket
                        if !tracker.simple && tracker.phase != .arrived { warnings }
                    }
                    .id(tracker.id)
                    .transition(.opacity)
                    if tracker.phase == .arrived {
                        arrivedActions
                    } else {
                        // 경로 기준은 열차를 고르기 전에만 묻는다. 고른 뒤에는 ‘다시 고르기’로 돌아와 바꾼다.
                        if canChooseRoute && stage == .picking { routeChooser.transition(rise) }
                        VStack(spacing: 20) {
                            // 남은 시간과 간편 알림의 단추. 보일 것이 없을 때는 빈 자리도 두지 않는다.
                            if tracker.simple || tracker.sleeping {
                                TripTools(tracker: tracker).id(tracker.legIndex).transition(rise)
                            }
                            if tracker.recovering {
                                Button("\(tracker.leg.destName)역에 도착했어요") { tracker.confirmArrival() }
                                    .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                            }
                            if !tracker.simple {
                                if !tracker.sleeping || tracker.phase == .lost {
                                    let showTrain = !tracker.boarded || tracker.recovering || tracker.expressNeedsCheck || tracker.phase == .lost
                                    if showTrain {
                                        trainSection
                                    }
                                    if tracker.boarded && !positionUncertain && tracker.phase != .lost {
                                        VStack(spacing: 8) {
                                            Text(tracker.currentStationLabel).eyebrow().foregroundStyle(Theme.ink)
                                            sign
                                        }
                                    }
                                    // 전체 경로는 접지 않는다. 지금 어디쯤인지와 갈아탈 구간을 누르지 않고도 볼 수 있어야 한다.
                                    Text("\(tracker.destName) 도착 예상 \(clock(tracker.secondsToFinal))" + (tracker.via.map { " · \($0) 경유" } ?? ""))
                                        .font(Theme.font(.subheadline).weight(.medium))
                                        .foregroundStyle(Theme.ink)
                                    trackCard
                                    // 타고 난 뒤에도 열차를 잘못 골랐으면 바꿀 수 있게 노선 그림 아래에 남긴다.
                                    if !showTrain { trainSection }
                                }
                            }
                        }
                        .id(tracker.id)
                        .transition(.opacity)
                    }
                }
                .padding(.vertical)
                .animation(.easeInOut(duration: 0.3), value: tracker.id)
                .animation(stageAnimation, value: stage)
                .animation(stageAnimation, value: tracker.sleeping)
            }
            .background(Theme.canvas)
            // 덜 쓰는 기능은 화면에 늘어놓지 않고, 아래의 단추로 올리는 시트에 모아 둔다.
            .safeAreaInset(edge: .bottom) {
                if stage != .arrived {
                    Button {
                        showsMore = true
                    } label: {
                        Label("더 보기", systemImage: "ellipsis")
                    }
                    .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                    // 단추가 카드의 글씨 위에 겹쳐 떠 있지 않게, 바탕을 깐 띠 위에 놓는다.
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .background(Theme.canvas)
                    .transition(.opacity)
                }
            }
            .sheet(isPresented: $showsMore) {
                TripMoreSheet(tracker: tracker)
                    .preferredColorScheme(model.settings.colorScheme)
            }
            .navigationTitle("\(tracker.originName) → \(tracker.destName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if tracker.phase != .arrived {
                        Button { model.showHome() } label: { Image(systemName: "house.fill") }
                            .accessibilityLabel("홈")
                            .accessibilityHint("안내를 계속하며 홈으로 이동합니다")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if tracker.phase == .arrived {
                        Button { model.endTrip() } label: { Text("닫기").barButtonText() }
                    } else {
                        Menu {
                            Button("출발역 변경", systemImage: "arrow.up.forward.circle") { changing = .departure }
                            Button(tracker.via == nil ? "경유역 추가" : "경유역 변경", systemImage: "arrow.triangle.turn.up.right.circle") { changing = .via }
                            if tracker.via != nil {
                                Button("경유역 지우기", systemImage: "xmark.circle", role: .destructive) {
                                    model.departure = tracker.originName
                                    model.via = nil
                                    model.startTrip(to: tracker.destName)
                                }
                            }
                            Button("도착역 변경", systemImage: "mappin.circle") { changing = .destination }
                            Divider()
                            Button("안내 종료", systemImage: "stop.circle", role: .destructive) { confirmingEnd = true }
                        } label: {
                            Text("경로 수정").barButtonText()
                        }
                    }
                }
            }
            // 막대의 버튼은 시스템이 그려서 눌림 표시를 바꿀 수 없다. 눌린 것을 손끝으로 알 수 있게 한다.
            .sensoryFeedback(.impact(weight: .medium), trigger: confirmingEnd) { _, now in now }
            .alert("안내를 끝낼까요?", isPresented: $confirmingEnd) {
                Button("안내 종료", role: .destructive) { model.endTrip() }
                Button("계속 안내받기", role: .cancel) {}
            } message: {
                Text("끝내면 하차 알림이 더 이상 울리지 않습니다.")
            }
            .sheet(item: $changing) { change in
                NavigationStack {
                    // 도착역을 바꿀 때는 출발역을, 나머지는 도착역을 목록에서 뺀다.
                    StationSearchView(title: change.title, prompt: "역 이름 또는 초성",
                                      exclude: change == .destination ? tracker.originName : tracker.destName) { station in
                        changing = nil
                        model.departure = change == .departure ? station : tracker.originName
                        model.via = change == .via ? station : tracker.via
                        model.startTrip(to: change == .destination ? station : tracker.destName)
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("닫기") { changing = nil }
                        }
                    }
                }
                .preferredColorScheme(model.settings.colorScheme)
            }
        }
        .tint(Theme.tint)
        .overlay(alignment: .top) {
            if let banner = model.banner {
                BannerView(banner: banner) { model.dismissBanner() }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(banner.id)
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: model.banner)
        .sensoryFeedback(trigger: tracker.phase) { _, new in
            switch new {
            case .arrived: .success
            case .riding(0): .warning
            case .lost: .error
            case .riding: .impact(weight: .light)
            default: nil
            }
        }
        .onChange(of: tracker.legIndex) { showsAllTrains = false }
        .onChange(of: tracker.id) { showsAllTrains = false }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = model.settings.keepAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: - 단계별 안내

    private var positionUncertain: Bool {
        tracker.recovering || tracker.quotaExceeded || tracker.errorMessage != nil || tracker.positionDelayed
    }

    private var ticket: some View {
        let phase = tracker.phase
        let approach = tracker.approachMessage(before: model.settings.alightStopsBefore)
        let leg = tracker.leg
        let uncertain = positionUncertain
        let urgent = !uncertain && !tracker.simple && (approach != nil || phase == .riding(0))
        return VStack(alignment: .leading, spacing: 9) {
            if phase == .arrived {
                Label("안내 완료", systemImage: "checkmark.circle.fill").eyebrow()
                focusTitle(tracker.headline)
            } else if phase == .choosing && !tracker.simple && !tracker.recovering {
                // 긴 문장을 큰 글씨로 적으면 어중간한 데서 줄이 바뀐다. 역 이름은 작게 위에 두고 할 일만 한 줄로 크게 적는다.
                // 경로 탭을 바꿔도 카드 높이가 달라지지 않게 세 줄 모두 한 줄로 묶는다. 넘치면 줄을 바꾸지 않고 글씨를 줄인다.
                Group {
                    Text("\(leg.boardName)역에서")
                    focusTitle("탑승할 열차를 골라 주세요")
                    Text(tracker.subheadline)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            } else if tracker.simple || tracker.recovering || phase == .lost {
                focusTitle(tracker.headline)
                Text(tracker.subheadline)
            } else if uncertain {
                focusTitle("열차 위치를 확인해 주세요")
                if let train = tracker.train { Text("마지막 위치 · \(leg.line.stations[train.stationIndex])") }
            } else if case .waiting(let n) = phase, let train = tracker.train {
                Text("\(leg.boardName) · \(train.terminus)행" + (tracker.pickedAutomatically ? " 자동 선택" : ""))
                if let due = tracker.arrival(of: train), due >= 45 || n > 0 {
                    focusTitle("\(minutes(due))분 후 도착")
                } else if n == 0 {
                    focusTitle("곧 도착")
                } else {
                    let wait = leg.line.seconds(from: train.stationIndex, to: leg.board, increasing: leg.increasing, by: train)
                    focusTitle("약 \(minutes(wait))분 후 도착")
                }
            } else if urgent, tracker.isLastLeg, case .riding(let stops) = phase {
                AlightNotice(station: leg.destName, timing: stops == 0 ? tracker.headline : "\(stops)정거장 후 하차")
                    .transition(reduceMotion ? .identity : .asymmetric(
                        insertion: .scale(scale: 0.9, anchor: .leading).combined(with: .opacity),
                        removal: .opacity
                    ))
            } else if urgent {
                Text(approach ?? tracker.headline)
                focusTitle("\(leg.destName) \(tracker.isLastLeg ? "하차" : "환승")")
                if !tracker.isLastLeg {
                    let next = tracker.legs[tracker.legIndex + 1]
                    HStack {
                        LineBadge(line: next.line)
                        Text(next.line.label(increasing: next.increasing, from: next.board))
                    }
                    if let door = tracker.fastTransferDoor {
                        Label("빠른 환승 \(door) · \(FastTransfer.describe(door))", systemImage: "figure.walk")
                            .font(Theme.font(.headline).weight(.semibold))
                    }
                }
            } else if case .riding(let n) = phase {
                Text("\(leg.destName) \(tracker.isLastLeg ? "하차" : "환승")까지")
                focusTitle("\(n)정거장 · 약 \(minutes(tracker.secondsToLegEnd))분")
                Text("\(clock(tracker.secondsToLegEnd)) 도착 예상")
            } else {
                focusTitle(tracker.headline)
            }
        }
        .font(Theme.font(.subheadline).weight(.medium))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .colorBlock(phase == .arrived ? Theme.blockDone : urgent ? Theme.blockAlert : stage == .onTrain ? Theme.blockArrival : Theme.blockRoute)
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: phase)
    }

    private func focusTitle(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(.title).weight(Theme.displayWeight))
            .monospacedDigit()
            .contentTransition(reduceMotion ? .identity : .numericText())
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 이전 역 · 이번 역 · 다음 역. 열차를 골랐으면 열차가 서거나 다음에 설 역이, 아니면 타는 역이 가운데에 온다.
    private var sign: some View {
        let strip = tracker.strip, line = tracker.leg.line
        let at = tracker.phase == .arrived ? strip.count - 1 : strip.firstIndex(of: tracker.currentStation) ?? tracker.focusIndex
        let name = { (i: Int) -> String? in strip.indices.contains(i) ? line.stations[strip[i]] : nil }
        return StationSign(previous: name(at - 1) ?? neighbor(of: strip[at], forward: false),
                           current: name(at) ?? tracker.currentStationName,
                           next: name(at + 1) ?? neighbor(of: strip[at], forward: true),
                           line: line, betweenStops: tracker.phase != .arrived && tracker.betweenStops)
            .padding(.horizontal)
    }

    /// 노선 띠 밖의 이웃 역 (타는 역의 앞 역, 내릴 역의 다음 역).
    private func neighbor(of index: Int, forward: Bool) -> String? {
        let leg = tracker.leg, line = leg.line, n = line.stations.count
        let raw = index + (forward == leg.increasing ? 1 : -1)
        if line.isLoop { return line.stations[(raw % n + n) % n] }
        return line.stations.indices.contains(raw) ? line.stations[raw] : nil
    }

    /// 지금 노선 그림으로 보고 있는 구간
    private var shownLeg: Int { tracker.previewIndex ?? tracker.legIndex }

    /// 구간 탭, 빠른 환승, 그리고 열차가 올라간 노선.
    private var trackCard: some View {
        let shown = shownLeg
        return VStack(alignment: .leading, spacing: 14) {
            if tracker.legs.count > 1 { legTabs }

            // 구간마다 글의 길이와 줄 수가 달라도 탭을 바꿀 때 카드 높이가 변하지 않게,
            // 모든 구간의 것을 겹쳐 놓아 가장 큰 것만큼 자리를 잡고 보고 있는 구간만 드러낸다.
            ZStack(alignment: .topLeading) {
                ForEach(tracker.legs.indices, id: \.self) { index in
                    legHeader(index)
                        .opacity(index == shown ? 1 : 0)
                        .accessibilityHidden(index != shown)
                }
            }

            TrainTrack(tracker: tracker, legIndex: shown)

            ZStack(alignment: .topLeading) {
                ForEach(tracker.legs.indices, id: \.self) { index in
                    Text(trackHint(index))
                        .font(Theme.font(.caption))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .opacity(index == shown ? 1 : 0)
                        .accessibilityHidden(index != shown)
                }
            }
            .padding(.horizontal, 16)
        }
        .foregroundStyle(Theme.ink)
        .padding(.vertical, 16)
        .hairlineCard()
        .padding(.horizontal)
    }

    /// 구간 하나의 설명: 노선과 방면, 정거장 수, 실시간 표시, 그리고 타고 있는 구간이면 빠른 환승.
    private func legHeader(_ index: Int) -> some View {
        let leg = tracker.legs[index]
        return VStack(alignment: .leading, spacing: 14) {
            // 한 줄에 다 들어가면 한 줄로, 글씨가 커서 넘치면 실시간 표시를 아랫줄로 내린다.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    LineBadge(line: leg.line, compact: true)
                    legSummary(leg).lineLimit(1).fixedSize()
                    Spacer(minLength: 8)
                    liveIndicator
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        LineBadge(line: leg.line, compact: true)
                        legSummary(leg).fixedSize(horizontal: false, vertical: true)
                    }
                    liveIndicator
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)

            if index == tracker.legIndex, tracker.approachMessage(before: model.settings.alightStopsBefore) == nil,
               let door = tracker.fastTransferDoor {
                HStack(spacing: 6) {
                    Image(systemName: "figure.walk")
                    Text("빠른 환승 ") + Text(door).fontWeight(.semibold).monospacedDigit() + Text(" · \(FastTransfer.describe(door))")
                }
                .font(Theme.font(.footnote))
                .padding(.horizontal, 16)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(tracker.leg.destName)역 빠른 환승은 \(FastTransfer.describe(door))")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legSummary(_ leg: Leg) -> some View {
        Text("\(leg.line.name) · \(leg.line.label(increasing: leg.increasing, from: leg.board)) · \(leg.stops)정거장")
            .font(Theme.font(.footnote).weight(.medium))
    }

    private func trackHint(_ shown: Int) -> String {
        if shown > tracker.legIndex { return "갈아탈 구간을 미리 보고 있습니다. 환승역에 도착하면 이동 시간을 고려해 열차를 자동으로 고릅니다." }
        if shown < tracker.legIndex { return "이미 지나온 구간입니다." }
        return tracker.train == nil ? "노선 위의 열차를 누르면 그 열차로 안내합니다. 이미 탔다면 타고 있는 열차를 누르세요." : "다른 열차를 누르면 그 열차로 바꿉니다."
    }

    /// 실제 위치를 받고 있는지. 갱신이 한동안 없으면 점이 꺼진다.
    private var liveIndicator: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            // 한도를 넘은 뒤에는 방금 받은 위치가 있어도 더 갱신되지 않으므로 실시간이라고 하지 않는다.
            let fresh = !positionUncertain && tracker.phase != .lost && (tracker.lastUpdated.map { context.date.timeIntervalSince($0) < 45 } ?? false)
            HStack(spacing: 5) {
                Circle()
                    .fill(fresh ? Theme.success : Theme.hairline)
                    .frame(width: 7, height: 7)
                let status = fresh ? "실시간" : tracker.quotaExceeded ? "갱신 멈춤" : tracker.recovering ? "예상 안내" : tracker.positionDelayed ? "위치 지연" : "확인 중"
                let age = (tracker.train?.receivedAt ?? tracker.lastUpdated).map { max(0, Int(context.date.timeIntervalSince($0))) }
                Text(status + (age.map { $0 < 60 ? " · \($0)초 전" : " · \($0 / 60)분 전" } ?? ""))
                    .font(Theme.font(.caption2).monospaced())
                    .tracking(0.4)
                    .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.surfaceSoft, in: Capsule())
            .fixedSize()
        }
    }

    private func clock(_ seconds: TimeInterval) -> String {
        Date().addingTimeInterval(seconds).formatted(date: .omitted, time: .shortened)
    }

    private func minutes(_ seconds: TimeInterval) -> Int { max(1, Int((seconds / 60).rounded())) }

    // MARK: - 그 아래

    /// 알림이 꺼져 있을 때의 안내. 이 화면에서 강조색 버튼을 쓰는 한 곳이다.
    /// 하루 조회 한도를 넘어 열차 위치를 받지 못할 때의 경고
    private var quotaBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(Theme.font(.title3))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("오늘 실시간 조회 마감")
                    .font(Theme.font(.headline))
                Text(quotaDetail)
                    .font(Theme.font(.footnote))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .colorBlock(Theme.blockAlert, radius: 16)
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
    }

    private var quotaDetail: String {
        tracker.boarded ? "마지막 위치 기준으로 알립니다. 역 이름을 직접 확인해 주세요." : "오늘은 승차·하차 알림을 받을 수 없습니다."
    }

    private var notificationBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.slash.fill")
            Text("하차 알림이 꺼져 있습니다.")
                .font(Theme.font(.footnote))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("켜기") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .buttonStyle(PillButtonStyle(kind: .promo, compact: true))
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .colorBlock(Theme.blockNotice, radius: 16)
        .padding(.horizontal)
    }

    /// 구간별 칩. 지금 가고 있는 구간만 진하게 보인다.
    /// 첫 열차를 타기 전까지만 경로를 바꿀 수 있다.
    private var canChooseRoute: Bool {
        model.routeOptions.count > 1 && tracker.legIndex == 0 && !tracker.boarded
    }

    private var routeChooser: some View {
        RouteChoices(options: model.routeOptions, selected: model.routeKind, choose: model.chooseRoute)
            .padding(.horizontal)
    }

    private var legTabs: some View {
        let shown = shownLeg
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(tracker.legs.enumerated()), id: \.offset) { index, leg in
                        let selected = index == shown
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy) { tracker.preview(index) }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(leg.line.badgeColor)
                                    .frame(width: 8, height: 8)
                                Text(leg.boardName)
                                Image(systemName: "arrow.right").font(.system(size: 9, weight: .semibold))
                                Text(leg.destName)
                                if index < tracker.legIndex {
                                    Image(systemName: "checkmark")
                                } else if index == tracker.legIndex {
                                    Image(systemName: "tram.fill").font(.system(size: 9, weight: .bold))
                                }
                            }
                            .font(Theme.font(.footnote).weight(.medium))
                            .foregroundStyle(selected ? Theme.onInk : Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? Theme.ink : Theme.surfaceSoft, in: Capsule())
                            .opacity(index < tracker.legIndex && !selected ? 0.5 : 1)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(PressableButtonStyle())
                        .id(index)
                        .accessibilityLabel("\(leg.line.name) \(leg.boardName)에서 \(leg.destName)까지\(index == tracker.legIndex ? ", 지금 구간" : "")")
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: shown, initial: true) { _, index in
                withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(index, anchor: .center) }
            }
        }
    }

    @ViewBuilder
    private var trainSection: some View {
        let line = tracker.leg.line
        VStack(alignment: .leading, spacing: 10) {
            if tracker.phase == .arrived {
                EmptyView()
            } else if stage == .onTrain, let train = tracker.train {
                sectionHeader(tracker.recovering ? "마지막으로 확인한 열차" : tracker.boarded ? "타고 있는 열차" : "기다리는 열차")
                // 열차를 잘못 골랐을 때, 타기 전 상태로 돌아가 다시 고르는 버튼.
                let reselect = Button("다시 고르기") { withAnimation(stageAnimation) { tracker.clearTrain() } }
                    .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                    .fixedSize()
                // 한 줄에 들어가면 버튼을 오른쪽에, 글씨가 커서 넘치면 아래에 둔다.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        ridingTrain(train, line: line, oneLine: true)
                        Spacer(minLength: 8)
                        reselect
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ridingTrain(train, line: line, oneLine: false)
                        reselect
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                // 목록에서 고른 줄이 이 카드로 이어지며 커진다.
                .matchedGeometryEffect(id: train.id, in: trainSpace)
            } else {
                sectionHeader("\(tracker.leg.boardName)역으로 오는 \(line.name) \(line.label(increasing: tracker.leg.increasing, from: tracker.leg.board)) 열차")
                if tracker.candidates.isEmpty {
                    HStack(spacing: 10) {
                        if tracker.lastUpdated == nil && tracker.errorMessage == nil { ProgressView() }
                        Text(emptyCandidatesText)
                            .font(Theme.font(.footnote))
                            .foregroundStyle(Theme.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .hairlineCard()
                } else {
                    // 한 장에 모으고 가는 선으로 나눈다. 고른 열차에는 체크가 붙는다.
                    // 먼 열차까지 늘어놓으면 화면이 길어지므로 먼저 올 것만 보이고, 나머지는 눌러서 펼친다.
                    // 고른 열차는 접어 두어도 보인다.
                    let all = tracker.candidates
                    let visible = showsAllTrains ? all
                        : all.enumerated().filter { $0.offset < Self.shownTrains || $0.element.id == tracker.trainNo }.map(\.element)
                    VStack(spacing: 0) {
                        ForEach(visible) { candidate in
                            if candidate.id != visible.first?.id { rowRule }
                            Button {
                                withAnimation(stageAnimation) { tracker.selectTrain(candidate.id) }
                            } label: {
                                candidateRow(candidate)
                            }
                            .buttonStyle(PressableButtonStyle(feedback: .impact(weight: .medium)))
                            .matchedGeometryEffect(id: candidate.id, in: trainSpace)
                        }
                        if all.count > visible.count || (showsAllTrains && all.count > Self.shownTrains) {
                            rowRule
                            Button {
                                withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { showsAllTrains.toggle() }
                            } label: {
                                HStack {
                                    Text(showsAllTrains ? "접기" : "뒤에 오는 열차 \(all.count - visible.count)대 더 보기")
                                    Spacer(minLength: 8)
                                    Image(systemName: showsAllTrains ? "chevron.up" : "chevron.down")
                                        .font(Theme.font(.footnote).weight(.medium))
                                }
                                .font(Theme.font(.subheadline).weight(.medium))
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PressableButtonStyle())
                        }
                    }
                    .hairlineCard()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    /// 열차 목록에서 줄 사이에 긋는 가는 선
    private var rowRule: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 1)
            .padding(.leading, 16)
    }

    /// 타고 있는 열차의 행선지와 지금 위치. `oneLine`이면 줄을 바꾸지 않은 너비로 잰다.
    private func ridingTrain(_ train: Train, line: SubwayLine, oneLine: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "tram.fill")
                .font(Theme.font(.subheadline).weight(.medium))
                .foregroundStyle(line.onBadge)
                .frame(width: 36, height: 36)
                .background(line.badgeColor, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("\(train.terminus)행")
                        .fontWeight(.medium)
                    if train.isExpress { Tag(text: train.isLimited ? "특급" : "급행", kind: .solid) }
                    if train.isLast { Tag(text: "막차", kind: .outline) }
                    if tracker.expressNeedsCheck { Tag(text: "정차 확인", kind: .alert) }
                }
                Text("\(line.stations[train.stationIndex]) \(train.status.text) · 열차번호 \(train.id)")
                    .font(Theme.font(.footnote))
                    .lineLimit(oneLine ? 1 : nil)
                    .fixedSize(horizontal: oneLine, vertical: true)
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .eyebrow()
            .padding(.horizontal, 4)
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
        // 서버가 알려 준 도착 예정은 굵게, 어림값은 "약"을 붙여 가늘게 적는다.
        let measured = tracker.arrival(of: train)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(candidate.stops == 0 ? "곧 도착" : "\(candidate.stops)정거장 전")
                        .font(Theme.font(.body).weight(.medium))
                    if train.isExpress { Tag(text: train.isLimited ? "특급" : "급행", kind: .solid) }
                    if train.isLast { Tag(text: "막차", kind: .outline) }
                    if !candidate.express.isReliable { Tag(text: "정차 확인", kind: .alert) }
                }
                Text("\(train.terminus)행 · \(line.stations[train.stationIndex]) \(train.status.text)")
                    .font(Theme.font(.footnote))
                if !candidate.express.isReliable {
                    Text("\(tracker.leg.destName)역에 서는 급행인지 확인하고 타세요.")
                        .font(Theme.font(.caption).weight(.medium))
                }
            }
            Spacer()
            if let measured, measured >= 45 || candidate.stops > 0 {
                Text("\(minutes(measured))분 후")
                    .fontWeight(.semibold)
                    .monospacedDigit()
            } else if candidate.stops > 0 {
                Text("약 \(minutes(wait))분")
                    .fontWeight(Theme.detailWeight)
                    .monospacedDigit()
            }
            // 고른 열차가 있을 때만 체크 자리를 둔다.
            if tracker.trainNo != nil {
                Image(systemName: "checkmark")
                    .font(Theme.font(.body).weight(.semibold))
                    .opacity(candidate.id == tracker.trainNo ? 1 : 0)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityAddTraits(candidate.id == tracker.trainNo ? [.isSelected] : [])
        .accessibilityElement(children: .combine)
        .accessibilityHint("이 열차로 안내를 시작합니다")
    }

    /// 놓치면 안 되는 경고만 화면에 남긴다. 갱신 시각과 다시 확인 단추는 ‘더 보기’ 시트에 있다.
    @ViewBuilder
    private var warnings: some View {
        if tracker.quotaExceeded {
            // 화면 맨 위의 경고가 대신 알린다.
        } else if let message = tracker.errorMessage {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(Theme.font(.footnote))
                .foregroundStyle(Theme.danger)
                .multilineTextAlignment(.leading)
                .padding(.horizontal)
        } else if let age = tracker.dataAge, tracker.positionDelayed {
            Label("열차 위치가 \(Int(age / 60))분 전 정보입니다. 실제 위치는 더 앞일 수 있습니다.", systemImage: "clock.badge.exclamationmark")
                .font(Theme.font(.footnote).weight(.medium))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal)
        }
    }

    private var favoriteButton: some View {
        Button {
            model.toggleFavorite(from: tracker.originName, to: tracker.destName, via: tracker.via)
        } label: {
            let saved = model.favorite(from: tracker.originName, to: tracker.destName, via: tracker.via) != nil
            Label(saved ? "즐겨찾기에서 이 경로 빼기" : "이 경로를 즐겨찾기에 추가", systemImage: saved ? "star.fill" : "star")
                .symbolEffect(.bounce, value: saved)
        }
        .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
    }

    private var arrivedActions: some View {
        VStack(spacing: 14) {
            Button {
                model.endTrip()
            } label: {
                Text("닫기")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(kind: .primary))
            .padding(.horizontal)
            favoriteButton
        }
    }
}

/// 안내 중에 덜 쓰는 기능을 모아 둔 시트. 화면에 늘 놓아 두지 않고 필요할 때만 올린다.
private struct TripMoreSheet: View {
    let tracker: TripTracker
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var restartFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("더 보기").sectionTitle()

                if let next = tracker.nextTrain(now: Date()) {
                    action("다음 열차로 변경 · \(next.train.terminus)행 \(next.id)", symbol: "arrow.forward.to.line") {
                        if tracker.nextTrain(now: Date())?.id == next.id { tracker.selectTrain(next.id) }
                    }
                }
                if tracker.sleeping || tracker.canStartSleep(now: Date()) {
                    action(tracker.sleeping ? "깨어 있어요 · 수면 모드 끄기" : "수면 모드 켜기", symbol: tracker.sleeping ? "sun.max" : "moon.zzz") {
                        tracker.setSleeping(!tracker.sleeping, now: Date())
                    }
                    if !tracker.sleeping {
                        Text("매 역 알림은 쉬고, 내릴 역이 가까워질 때만 알립니다.").finePrint()
                    }
                }
                let saved = model.favorite(from: tracker.originName, to: tracker.destName, via: tracker.via) != nil
                action(saved ? "즐겨찾기에서 이 경로 빼기" : "이 경로를 즐겨찾기에 추가", symbol: saved ? "star.fill" : "star", closes: false) {
                    model.toggleFavorite(from: tracker.originName, to: tracker.destName, via: tracker.via)
                }

                if !tracker.simple {
                    HStack(spacing: 10) {
                        if let updated = tracker.lastUpdated {
                            Text("\(updated.formatted(date: .omitted, time: .standard)) 갱신")
                                .font(Theme.font(.footnote))
                                .monospacedDigit()
                        } else {
                            Text("아직 열차 위치를 받지 못했습니다").font(Theme.font(.footnote))
                        }
                        Spacer(minLength: 8)
                        Button {
                            tracker.start()
                        } label: {
                            if tracker.isRefreshing {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                        .buttonStyle(CircleIconButtonStyle(size: 34))
                        .disabled(!tracker.canRefreshManually)
                        .accessibilityLabel("지금 다시 확인")
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .hairlineCard()
                    .padding(.top, 6)

                    if model.settings.liveActivity && tracker.phase != .arrived {
                        action("잠금 화면 안내 다시 띄우기", symbol: "lock.rotation", closes: false) {
                            if model.restartLive() { dismiss() } else { restartFailed = true }
                        }
                    }
                    Text("“약”이 붙은 시각은 역 사이 평균 운행 시간으로 어림한 값입니다.").finePrint()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Theme.canvas)
        .alert("잠금 화면 안내를 띄울 수 없어요", isPresented: $restartFailed) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("iPhone 설정에서 스테이션의 실시간 현황이 허용되어 있는지 확인하세요. 기존 안내는 계속됩니다.")
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(Theme.tint)
    }

    /// 시트의 단추 하나. 누르면 한 일이 화면에 바로 보이도록 시트를 내린다.
    private func action(_ title: String, symbol: String, closes: Bool = true, perform: @escaping () -> Void) -> some View {
        Button {
            perform()
            if closes { dismiss() }
        } label: {
            Label(title, systemImage: symbol)
                .symbolEffect(.bounce, value: symbol)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PillButtonStyle(kind: .secondary))
    }
}

/// 앱이 열려 있을 때 시스템 배너 대신 띄우는 알림. 앱의 화면 모드(다크·라이트)를 따른다.
private struct BannerView: View {
    let banner: InAppBanner
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            AppMark(size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(banner.title)
                    .font(Theme.font(.subheadline).weight(.semibold))
                Text(banner.body)
                    .font(Theme.font(.footnote))
            }
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .hairlineCard()
        // 화면 위에 떠 있는 것이라 여기에만 옅은 그림자를 둔다.
        .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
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

/// 열차에 붙는 작은 딱지
struct Tag: View {
    enum Kind {
        /// 검게 채운 것: 급행·특급
        case solid
        /// 테두리만: 막차
        case outline
        /// 강조색: 꼭 확인해야 하는 것
        case alert
    }

    let text: String
    let kind: Kind

    var body: some View {
        Text(text)
            .font(Theme.font(.caption2).weight(.semibold))
            .foregroundStyle(kind == .solid ? Theme.onInk : kind == .alert ? Theme.onAccent : Theme.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(kind == .solid ? Theme.ink : kind == .alert ? Theme.accent : Color.clear, in: Capsule())
            .overlay { if kind == .outline { Capsule().strokeBorder(Theme.ink, lineWidth: 1) } }
    }
}

struct AlightNotice: View {
    let station: String
    let timing: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(timing)
                .font(Theme.font(.title2).weight(.bold))
                .monospacedDigit()
                .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
            Text(station)
                .font(Theme.font(.largeTitle).weight(Theme.displayWeight))
                .accessibilityAddTraits(.isHeader)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
