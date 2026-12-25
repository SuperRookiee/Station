import SwiftUI

struct TripView: View {
    let tracker: TripTracker
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var changing: RouteChange?
    @State private var confirmingEnd = false

    /// 안내 중에 바꿀 수 있는 것
    private enum RouteChange: String, Identifiable {
        case departure, via
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if model.notificationsDenied && tracker.phase != .arrived { notificationBanner }
                    header
                    sign
                    if tracker.phase == .arrived {
                        arrivedActions
                    } else {
                        if canChooseRoute { routeChooser }
                        trackCard
                        trainSection
                        arrivalCard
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
                        Menu("경로변경") {
                            Button("출발역 변경", systemImage: "arrow.up.forward.circle") { changing = .departure }
                            Button(tracker.via == nil ? "경유역 추가" : "경유역 변경", systemImage: "arrow.triangle.turn.up.right.circle") { changing = .via }
                            if tracker.via != nil {
                                Button("경유역 지우기", systemImage: "xmark.circle", role: .destructive) {
                                    model.via = nil
                                    model.startTrip(to: tracker.destName)
                                }
                            }
                        }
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
            .sheet(item: $changing) { change in
                NavigationStack {
                    StationSearchView(title: change == .departure ? "출발역 변경" : "경유역",
                                      prompt: "역 이름 또는 초성", exclude: tracker.destName) { station in
                        changing = nil
                        if change == .departure { model.departure = station } else { model.via = station }
                        model.startTrip(to: tracker.destName)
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

    // MARK: - 맨 위: 제목과 역 이름판

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if case .riding(let n) = tracker.phase, n > 0 {
                    Text("이번 정거장은 ") + Text(tracker.currentStationName).foregroundStyle(tracker.leg.line.color) + Text("입니다")
                } else {
                    Text(tracker.headline)
                }
            }
            .font(.title2.bold())
            .fixedSize(horizontal: false, vertical: true)
            Text(tracker.subheadline)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let via = tracker.via {
                Label("\(via) 경유", systemImage: "arrow.triangle.turn.up.right.circle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
        .animation(.default, value: tracker.phase)
    }

    /// 이전 역 · 이번 역 · 다음 역. 열차를 골랐으면 열차가 있는 역이, 아니면 타는 역이 가운데에 온다.
    private var sign: some View {
        let strip = tracker.strip, line = tracker.leg.line
        let at = tracker.phase == .arrived ? strip.count - 1 : tracker.focusIndex
        let name = { (i: Int) -> String? in strip.indices.contains(i) ? line.stations[strip[i]] : nil }
        return StationSign(previous: name(at - 1) ?? neighbor(of: strip[at], forward: false),
                           current: name(at) ?? tracker.currentStationName,
                           next: name(at + 1) ?? neighbor(of: strip[at], forward: true),
                           line: line)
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
        let shown = shownLeg, leg = tracker.legs[shown]
        return VStack(alignment: .leading, spacing: 12) {
            if tracker.legs.count > 1 { legTabs }

            HStack(spacing: 8) {
                LineBadge(line: leg.line, compact: true)
                Text("\(leg.line.name) · \(leg.line.label(increasing: leg.increasing, from: leg.board)) · \(leg.stops)정거장")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                liveIndicator
            }
            .padding(.horizontal, 14)

            if shown == tracker.legIndex, let door = tracker.fastTransferDoor {
                HStack(spacing: 6) {
                    Image(systemName: "figure.walk")
                    Text("빠른 환승 ") + Text(door).bold().monospacedDigit() + Text(" · \(FastTransfer.describe(door))")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(tracker.leg.destName)역 빠른 환승은 \(FastTransfer.describe(door))")
            }

            TrainTrack(tracker: tracker, legIndex: shown)

            Text(trackHint(shown))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
        }
        .padding(.vertical, 14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal)
    }

    private func trackHint(_ shown: Int) -> String {
        if shown > tracker.legIndex { return "갈아탈 구간을 미리 보고 있습니다. 탈 열차는 환승역에 닿으면 가장 먼저 오는 것으로 자동으로 정해집니다." }
        if shown < tracker.legIndex { return "이미 지나온 구간입니다." }
        return tracker.train == nil ? "노선 위의 열차를 누르면 그 열차로 안내합니다." : "다른 열차를 누르면 그 열차로 바꿉니다."
    }

    /// 실제 위치를 받고 있는지. 갱신이 한동안 없으면 회색으로 바뀐다.
    private var liveIndicator: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let fresh = tracker.lastUpdated.map { context.date.timeIntervalSince($0) < 45 } ?? false
            HStack(spacing: 5) {
                Circle()
                    .fill(fresh ? Color.green : Color(.systemGray2))
                    .frame(width: 7, height: 7)
                Text(fresh ? "실시간" : "확인 중")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .fixedSize()
        }
    }

    /// 도착 예상 시각. 갈아타는 경로면 환승역 도착 시각도 함께 보인다.
    private var arrivalCard: some View {
        VStack(spacing: 0) {
            HStack {
                Label("도착 예상", systemImage: "clock")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(clock(tracker.secondsToFinal))
                    .font(.headline)
                    .monospacedDigit()
                Text("· 약 \(minutes(tracker.secondsToFinal))분")
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            if !tracker.isLastLeg {
                Divider().padding(.leading, 14)
                HStack {
                    Label("\(tracker.leg.destName) 환승", systemImage: "arrow.triangle.swap")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(clock(tracker.secondsToLegEnd))
                        .monospacedDigit()
                }
                .padding(14)
            }
        }
        .font(.subheadline)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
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
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

    /// 구간마다 탭 하나. 누르면 그 구간의 노선과 열차를 본다. 지금 타는 구간에는 열차 표시가 붙는다.
    private var legTabs: some View {
        let shown = shownLeg
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(tracker.legs.enumerated()), id: \.offset) { index, leg in
                        let selected = index == shown
                        Button {
                            withAnimation(.snappy) { tracker.preview(index) }
                        } label: {
                            HStack(spacing: 5) {
                                if index == tracker.legIndex {
                                    Image(systemName: "tram.fill").font(.system(size: 9, weight: .bold))
                                }
                                Text(leg.boardName)
                                Image(systemName: "arrowtriangle.right.fill").font(.system(size: 6))
                                Text(leg.destName)
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(selected ? Color.white : leg.line.color)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? AnyShapeStyle(leg.line.badgeColor) : AnyShapeStyle(Color(.tertiarySystemFill)), in: Capsule())
                            .opacity(index < tracker.legIndex && !selected ? 0.5 : 1)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(index)
                        .accessibilityLabel("\(leg.line.name) \(leg.boardName)에서 \(leg.destName)까지\(index == tracker.legIndex ? ", 지금 구간" : "")")
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }
                .padding(.horizontal, 14)
            }
            .onChange(of: shown, initial: true) { _, index in
                withAnimation { proxy.scrollTo(index, anchor: .center) }
            }
        }
    }

    @ViewBuilder
    private var trainSection: some View {
        let line = tracker.leg.line
        VStack(alignment: .leading, spacing: 8) {
            if tracker.phase == .arrived {
                EmptyView()
            } else if tracker.boarded, let train = tracker.train {
                sectionHeader("타고 있는 열차")
                HStack(spacing: 12) {
                    Image(systemName: "tram.fill")
                        .foregroundStyle(line.color)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("\(train.terminus)행")
                            if train.isExpress { Tag(text: train.isLimited ? "특급" : "급행", color: .red) }
                            if train.isLast { Tag(text: "막차", color: .purple) }
                            if tracker.expressNeedsCheck { Tag(text: "정차 확인", color: .orange) }
                        }
                        Text("\(line.stations[train.stationIndex]) \(train.status.text) · 열차번호 \(train.id)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    // 열차를 잘못 골랐을 때, 타기 전 상태로 돌아가 다시 고른다.
                    Button("다시 고르기") { tracker.clearTrain() }
                        .font(.subheadline)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                sectionHeader("\(tracker.leg.boardName)역으로 오는 \(line.name) \(line.label(increasing: tracker.leg.increasing, from: tracker.leg.board)) 열차")
                if tracker.candidates.isEmpty {
                    HStack(spacing: 10) {
                        if tracker.lastUpdated == nil && tracker.errorMessage == nil { ProgressView() }
                        Text(emptyCandidatesText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    // 설정 앱의 목록처럼 한 장에 모으고 가는 선으로 나눈다. 고른 열차에는 체크가 붙는다.
                    VStack(spacing: 0) {
                        ForEach(tracker.candidates) { candidate in
                            if candidate.id != tracker.candidates.first?.id { Divider().padding(.leading, 16) }
                            Button {
                                tracker.selectTrain(candidate.id)
                            } label: {
                                candidateRow(candidate)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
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
        // 서버가 알려 준 도착 예정이 있으면 그 값을 쓰고, 없으면 어림값에 "약"을 붙인다.
        let measured = tracker.arrival(of: train)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(candidate.stops == 0 ? "곧 도착" : "\(candidate.stops)정거장 전")
                        .font(.body.weight(.medium))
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
            if let measured, measured >= 45 || candidate.stops > 0 {
                Text("\(minutes(measured))분 후")
                    .monospacedDigit()
            } else if candidate.stops > 0 {
                Text("약 \(minutes(wait))분")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            // 고른 열차가 있을 때만 체크 자리를 둔다.
            if tracker.trainNo != nil {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .opacity(candidate.id == tracker.trainNo ? 1 : 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityAddTraits(candidate.id == tracker.trainNo ? [.isSelected] : [])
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
                    Text("\(updated.formatted(date: .omitted, time: .standard)) 갱신")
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
