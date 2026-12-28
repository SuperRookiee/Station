import SwiftUI

/// 역 이름판. 가운데에 이번 역, 양옆에 이전 역과 다음 역을 둔다. 열차는 왼쪽에서 오른쪽으로 간다.
struct StationSign: View {
    let previous: String?
    let current: String
    let next: String?
    let line: SubwayLine
    let betweenStops: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                side(previous, leading: true)
                Spacer(minLength: 150)
                side(next, leading: false)
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(line.badgeColor, in: Capsule())

            Text(current)
                .font(Theme.font(.title2).weight(.semibold))
                .tracking(-0.3)
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .id(current)
                .transition(reduceMotion ? .opacity : .push(from: .trailing))
                .padding(.horizontal, 22)
                .frame(width: 164, height: 58)
                .clipShape(Capsule())
                .background(.white, in: Capsule())
                .overlay { Capsule().strokeBorder(line.badgeColor, lineWidth: 4) }
        }
        .animation(.easeInOut(duration: 0.26), value: current)
        .animation(.easeInOut(duration: 0.3), value: line.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([previous.map { (betweenStops ? "출발한 역 " : "이전 역 ") + $0 },
                             (betweenStops ? "다음 역 " : "이번 역 ") + current,
                             next.map { (betweenStops ? "그다음 역 " : "다음 역 ") + $0 }]
            .compactMap { $0 }.joined(separator: ", "))
    }

    @ViewBuilder
    private func side(_ name: String?, leading: Bool) -> some View {
        HStack(spacing: 5) {
            if let name {
                if leading { Image(systemName: "arrowtriangle.left.fill").font(.system(size: 8)) }
                Text(name)
                    .contentTransition(.opacity)
                    .font(Theme.font(.subheadline).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !leading { Image(systemName: "arrowtriangle.right.fill").font(.system(size: 8)) }
            }
        }
        .foregroundStyle(line.onBadge)
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }
}

/// 경로의 한 구간을 가로 노선으로 그리고, 그 노선을 달리는 열차를 모두 올린다. 진행 방향은 항상 왼쪽에서 오른쪽이다.
/// 지금 타는 구간이면 열차를 눌러 탈 열차를 고르거나 바꿀 수 있고, 다른 구간이면 보기만 한다.
struct TrainTrack: View {
    let tracker: TripTracker
    /// 그릴 구간
    let legIndex: Int

    @State private var browsing = false
    private static let cell: CGFloat = 66
    /// 선이 놓이는 높이. 딱지를 두 줄로 쌓아야 하면 `raise`만큼 더 내린다.
    private static let trackY: CGFloat = 62
    private static let raise: CGFloat = 34
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let below: CGFloat = 66

    private var isCurrent: Bool { legIndex == tracker.legIndex }

    /// 노선 위에 놓을 열차 하나
    private struct Placed: Identifiable {
        let train: Train
        let position: Double
        /// 앞 열차와 너무 가까워 딱지를 윗줄로 올렸는지
        let raised: Bool
        var id: String { train.id }
    }

    var body: some View {
        let strip = tracker.strip(forLeg: legIndex)
        // 역이 몇 개 안 되면 가운데에 놓고, 화면을 넘으면 옆으로 넘겨 본다.
        ViewThatFits(in: .horizontal) {
            diagram(strip).frame(maxWidth: .infinity)
            ScrollViewReader { proxy in
                VStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        diagram(strip).padding(.horizontal, 30)
                    }
                    .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { drag in
                        if isCurrent, tracker.train != nil, abs(drag.translation.width) > abs(drag.translation.height) {
                            browsing = true
                        }
                    })
                    .onChange(of: tracker.trainNo) { browsing = false }
                    .onChange(of: tracker.focusIndex(forLeg: legIndex), initial: true) { _, index in
                        guard !browsing, strip.indices.contains(index) else { return }
                        withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(strip[index], anchor: .center) }
                    }
                    if browsing && isCurrent && tracker.train != nil {
                        Button("현재 열차로") {
                            browsing = false
                            let index = tracker.focusIndex
                            guard strip.indices.contains(index) else { return }
                            withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(strip[index], anchor: .center) }
                        }
                        .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                    }
                }
            }
        }
        // 칸 너비가 정해진 그림이라 글씨를 한없이 키울 수 없다. 역 이름은 VoiceOver로도 읽힌다.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .id(legIndex)
    }

    private func x(_ position: Double) -> CGFloat { Self.cell * (CGFloat(position) + 0.5) }

    /// 열차를 왼쪽부터 놓으면서, 딱지가 앞 열차와 겹치면 윗줄로 올린다.
    private func place(_ trains: [Train], on strip: [Int], at date: Date) -> [Placed] {
        var last = [-10.0, -10.0]   // 줄마다 마지막으로 놓은 딱지의 자리
        return trains.compactMap { train in tracker.position(of: train, onLeg: legIndex, in: strip, at: date).map { (train, $0) } }
            .sorted { $0.1 < $1.1 }
            .map { train, position in
                let lane = position - last[0] >= 0.95 ? 0 : position - last[1] >= 0.95 ? 1 : 0
                last[lane] = position
                return Placed(train: train, position: position, raised: lane == 1)
            }
    }

    private func diagram(_ strip: [Int]) -> some View {
        let leg = tracker.legs[legIndex], line = leg.line
        let boardAt = strip.firstIndex(of: leg.board) ?? 0
        let destAt = strip.count - 1
        let selected = isCurrent ? tracker.train : nil
        let trains = tracker.trains(onLeg: legIndex)
        let viaKey = tracker.via.map(SubwayLine.transferKey)
        // 아래는 1초마다 다시 그리므로, 그사이 바뀌지 않는 것(고를 수 있는 열차, 역마다 붙는 표시)은 여기서 한 번만 가린다.
        let selectableIDs = isCurrent ? Set(trains.filter(tracker.canSelect).map(\.id)) : []
        let marks: [String?] = strip.enumerated().map { position, stationIndex in
            position == destAt ? (legIndex == tracker.legs.count - 1 ? "하차" : "환승")
                : position == boardAt && !(isCurrent && tracker.boarded) ? (legIndex == 0 ? "승차" : "갈아타기")
                : position > boardAt && SubwayLine.transferKey(line.stations[stationIndex]) == viaKey ? "경유" : nil
        }
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let placed = place(trains, on: strip, at: context.date)
            // 갈아타는 경로에서는 윗줄 자리를 늘 잡아 둔다. 보고 있지 않은 구간의 열차는 받아 두지 않으므로
            // 그 구간이 딱지를 쌓을지 미리 알 수 없고, 자리를 그때그때 잡으면 구간 탭을 바꿀 때 카드 높이가 달라진다.
            let stacked = tracker.legs.count > 1 || placed.contains { $0.raised }
            let trackY = Self.trackY + (stacked ? Self.raise : 0)
            let mine = placed.first { $0.id == selected?.id }?.position
            // 색을 칠하는 구간: 고른 열차(없으면 타는 역)부터 내릴 역까지. 나머지는 회색으로 둔다.
            let from = min(max(mine ?? Double(boardAt), 0), Double(destAt))
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Theme.hairline)
                    .frame(width: Self.cell * CGFloat(max(strip.count - 1, 0)), height: 4)
                    .offset(x: x(0), y: trackY - 2)
                Capsule()
                    .fill(line.color)
                    .frame(width: max(x(Double(destAt)) - x(from), 0), height: 4)
                    .offset(x: x(from), y: trackY - 2)
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: from)

                // 역은 실제 자리를 차지하게 늘어놓는다. 그래야 그 역으로 화면을 넘길 수 있다.
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(strip.enumerated()), id: \.element) { position, stationIndex in
                        let name = line.stations[stationIndex]
                        let passed = mine.map { Double(position) < $0 - 0.01 } ?? (position < boardAt)
                        stop(name: name, color: line.color, passed: passed, mark: marks[position], trackY: trackY)
                            .frame(width: Self.cell)
                            .id(stationIndex)
                    }
                }

                ForEach(placed) { item in
                    let isMine = item.id == selected?.id
                    let selectable = !isMine && selectableIDs.contains(item.id)
                    Button {
                        tracker.selectTrain(item.id)
                    } label: {
                        marker(item.train, color: line.color, selected: isMine, raised: item.raised, trackY: trackY)
                    }
                    .buttonStyle(PressableButtonStyle(feedback: .impact(weight: .medium)))
                    // 고를 수 없는 열차는 흐리게만 한다. (비활성 버튼으로 두면 미리 보기의 열차까지 흐려진다.)
                    .allowsHitTesting(selectable)
                    .opacity(isMine || selectable || !isCurrent ? 1 : 0.4)
                    .keyframeAnimator(initialValue: CGFloat(1), trigger: isMine) { content, size in
                        content.scaleEffect(size, anchor: .bottom)
                    } keyframes: { _ in
                        CubicKeyframe(isMine && !reduceMotion ? 1.12 : 1, duration: 0.14)
                        CubicKeyframe(1, duration: 0.18)
                    }
                    .offset(x: x(item.position) - Self.cell / 2)
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: item.position)
                    .zIndex(isMine ? 1 : 0)
                    .accessibilityLabel("\(item.train.terminus)행 열차, \(line.stations[item.train.stationIndex]) \(item.train.status.text)\(isMine ? ", 고른 열차" : "")")
                    .accessibilityHint(selectable ? "이 열차로 바꿉니다" : "")
                }
            }
            .frame(width: Self.cell * CGFloat(strip.count), height: trackY + Self.below, alignment: .topLeading)
            .animation(reduceMotion ? nil : .snappy, value: trackY)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
    }

    /// 역 하나: 선 위의 점, 그 아래 이름, 타고 내리는 역이면 그 표시.
    private func stop(name: String, color: Color, passed: Bool, mark: String?, trackY: CGFloat) -> some View {
        let emphasized = mark != nil
        return VStack(spacing: 0) {
            Circle()
                .fill(emphasized && !passed ? AnyShapeStyle(color) : AnyShapeStyle(Theme.card))
                .stroke(passed ? Color(.systemGray3) : color, lineWidth: 2.5)
                .frame(width: emphasized ? 14 : 9, height: emphasized ? 14 : 9)
                .frame(height: 14)
                .padding(.top, trackY - 7)
            Text(name)
                .font(Theme.font(.caption).weight(emphasized ? .semibold : .regular))
                .foregroundStyle(passed ? AnyShapeStyle(Color(.systemGray)) : AnyShapeStyle(Theme.ink))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .padding(.top, 8)
                .padding(.horizontal, 2)
            if let mark {
                Text(mark)
                    .font(Theme.font(.caption2).monospaced())
                    .tracking(0.4)
                    .foregroundStyle(passed ? AnyShapeStyle(Color(.systemGray)) : AnyShapeStyle(Theme.ink))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mark.map { "\(name), \($0)" } ?? name)
    }

    /// 열차 표시: 선 위에 놓인 열차와, 그 위의 행선지 딱지. 딱지를 윗줄로 올렸으면 가는 선으로 잇는다.
    private func marker(_ train: Train, color: Color, selected: Bool, raised: Bool, trackY: CGFloat) -> some View {
        let gap: CGFloat = raised ? 5 + Self.raise : 5
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                Text("\(train.terminus)행")
                    .font(Theme.font(size: 11, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(train.isExpress ? (train.isLimited ? "특급" : "급행") : train.id)
                    .font(.system(size: 9, weight: train.isExpress ? .bold : .regular, design: .monospaced))
                    .foregroundStyle(train.isExpress ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.ink))
            }
            .padding(.horizontal, 6)
            .frame(width: Self.cell - 6, height: 30)
            .background(selected ? AnyShapeStyle(Theme.card) : AnyShapeStyle(Theme.surfaceSoft),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(color, lineWidth: 1.5) }
            }

            Rectangle()
                .fill(raised ? Color(.systemGray3) : Color.clear)
                .frame(width: 1.5, height: gap)

            Image(systemName: "tram.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(selected ? tracker.legs[legIndex].line.onBadge : color)
                .frame(width: 28, height: 28)
                .background(selected ? AnyShapeStyle(color) : AnyShapeStyle(Theme.card), in: Circle())
                .overlay { Circle().strokeBorder(selected ? Theme.card : color, lineWidth: 2) }
        }
        // 열차 동그라미의 가운데가 선에 오도록 맞춘다.
        .padding(.top, trackY - 14 - gap - 30)
        .frame(width: Self.cell)
        .contentShape(Rectangle())
    }

    private var summary: String {
        let leg = tracker.legs[legIndex]
        let count = tracker.trains(onLeg: legIndex).count
        let position = isCurrent
            ? tracker.train.map { "고른 열차는 \(leg.line.stations[$0.stationIndex]) \($0.status.text)" } ?? "열차를 아직 고르지 않음"
            : "미리 보기"
        return "\(leg.line.name) \(leg.boardName)에서 \(leg.destName)까지 \(leg.stops)정거장. 열차 \(count)대. \(position)"
    }
}
