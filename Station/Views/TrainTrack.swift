import SwiftUI

/// 역 이름판. 가운데에 이번 역, 양옆에 이전 역과 다음 역을 둔다. 열차는 왼쪽에서 오른쪽으로 간다.
struct StationSign: View {
    let previous: String?
    let current: String
    let next: String?
    let line: SubwayLine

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
                .font(.title2.bold())
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 22)
                .frame(width: 164, height: 58)
                .background(.white, in: Capsule())
                .overlay { Capsule().strokeBorder(line.badgeColor, lineWidth: 4) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([previous.map { "이전 역 \($0)" }, "이번 역 \(current)", next.map { "다음 역 \($0)" }]
            .compactMap { $0 }.joined(separator: ", "))
    }

    @ViewBuilder
    private func side(_ name: String?, leading: Bool) -> some View {
        HStack(spacing: 5) {
            if let name {
                if leading { Image(systemName: "arrowtriangle.left.fill").font(.system(size: 8)) }
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !leading { Image(systemName: "arrowtriangle.right.fill").font(.system(size: 8)) }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }
}

/// 경로의 한 구간을 가로 노선으로 그리고, 그 노선을 달리는 열차를 모두 올린다. 진행 방향은 항상 왼쪽에서 오른쪽이다.
/// 지금 타는 구간이면 열차를 눌러 탈 열차를 고르거나 바꿀 수 있고, 다른 구간이면 보기만 한다.
struct TrainTrack: View {
    let tracker: TripTracker
    /// 그릴 구간
    let legIndex: Int

    private static let cell: CGFloat = 66
    private static let trackY: CGFloat = 62
    private static let height: CGFloat = 128

    private var isCurrent: Bool { legIndex == tracker.legIndex }

    var body: some View {
        let strip = tracker.strip(forLeg: legIndex)
        // 역이 몇 개 안 되면 가운데에 놓고, 화면을 넘으면 옆으로 넘겨 본다.
        ViewThatFits(in: .horizontal) {
            diagram(strip).frame(maxWidth: .infinity)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    diagram(strip).padding(.horizontal, 30)
                }
                .onChange(of: tracker.focusIndex(forLeg: legIndex), initial: true) { _, index in
                    guard strip.indices.contains(index) else { return }
                    withAnimation { proxy.scrollTo(strip[index], anchor: .center) }
                }
            }
        }
        .id(legIndex)
    }

    private func x(_ position: Double) -> CGFloat { Self.cell * (CGFloat(position) + 0.5) }

    private func diagram(_ strip: [Int]) -> some View {
        let leg = tracker.legs[legIndex], line = leg.line
        let boardAt = strip.firstIndex(of: leg.board) ?? 0
        let destAt = strip.count - 1
        let selected = isCurrent ? tracker.train : nil
        let others = tracker.trains(onLeg: legIndex).filter { $0.id != selected?.id }
        let viaKey = tracker.via.map(SubwayLine.transferKey)
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let mine = selected.flatMap { tracker.position(of: $0, onLeg: legIndex, at: context.date) }
            // 색을 칠하는 구간: 고른 열차(없으면 타는 역)부터 내릴 역까지. 나머지는 회색으로 둔다.
            let from = min(max(mine ?? Double(boardAt), 0), Double(destAt))
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color(.systemGray4))
                    .frame(width: Self.cell * CGFloat(max(strip.count - 1, 0)), height: 4)
                    .offset(x: x(0), y: Self.trackY - 2)
                Capsule()
                    .fill(line.color)
                    .frame(width: max(x(Double(destAt)) - x(from), 0), height: 4)
                    .offset(x: x(from), y: Self.trackY - 2)

                // 역은 실제 자리를 차지하게 늘어놓는다. 그래야 그 역으로 화면을 넘길 수 있다.
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(strip.enumerated()), id: \.element) { position, stationIndex in
                        let name = line.stations[stationIndex]
                        let passed = mine.map { Double(position) < $0 - 0.01 } ?? (position < boardAt)
                        let mark: String? = position == destAt ? (legIndex == tracker.legs.count - 1 ? "하차" : "환승")
                            : position == boardAt && !(isCurrent && tracker.boarded) ? (legIndex == 0 ? "승차" : "갈아타기")
                            : position > boardAt && SubwayLine.transferKey(name) == viaKey ? "경유" : nil
                        stop(name: name, color: line.color, passed: passed, mark: mark)
                            .frame(width: Self.cell)
                            .id(stationIndex)
                    }
                }

                ForEach(others) { train in
                    if let position = tracker.position(of: train, onLeg: legIndex, at: context.date) {
                        let selectable = isCurrent && tracker.canSelect(train)
                        Button {
                            tracker.selectTrain(train.id)
                        } label: {
                            marker(train, color: line.color, selected: false)
                        }
                        .buttonStyle(.plain)
                        // 고를 수 없는 열차는 흐리게만 한다. (비활성 버튼으로 두면 미리 보기의 열차까지 흐려진다.)
                        .allowsHitTesting(selectable)
                        .opacity(selectable || !isCurrent ? 1 : 0.4)
                        .offset(x: x(position) - Self.cell / 2)
                        .animation(.linear(duration: 1), value: position)
                        .accessibilityLabel("\(train.terminus)행 열차, \(line.stations[train.stationIndex]) \(train.status.text)")
                        .accessibilityHint(selectable ? "이 열차로 바꿉니다" : "")
                    }
                }

                if let mine, let selected {
                    marker(selected, color: line.color, selected: true)
                        .offset(x: x(mine) - Self.cell / 2)
                        .animation(.linear(duration: 1), value: mine)
                        .zIndex(1)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: Self.cell * CGFloat(strip.count), height: Self.height, alignment: .topLeading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
    }

    /// 역 하나: 선 위의 점, 그 아래 이름, 타고 내리는 역이면 그 표시.
    private func stop(name: String, color: Color, passed: Bool, mark: String?) -> some View {
        let emphasized = mark != nil
        return VStack(spacing: 0) {
            Circle()
                .fill(emphasized && !passed ? AnyShapeStyle(color) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
                .stroke(passed ? Color(.systemGray3) : color, lineWidth: 2.5)
                .frame(width: emphasized ? 14 : 9, height: emphasized ? 14 : 9)
                .frame(height: 14)
                .padding(.top, Self.trackY - 7)
            Text(name)
                .font(emphasized ? .caption.bold() : .caption)
                .foregroundStyle(passed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .padding(.top, 8)
                .padding(.horizontal, 2)
            if let mark {
                Text(mark)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(passed ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mark.map { "\(name), \($0)" } ?? name)
    }

    /// 열차 표시: 선 위에 놓인 열차와, 그 위의 행선지.
    private func marker(_ train: Train, color: Color, selected: Bool) -> some View {
        VStack(spacing: 5) {
            VStack(spacing: 0) {
                Text("\(train.terminus)행")
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(train.isExpress ? (train.isLimited ? "특급" : "급행") : train.id)
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(train.isExpress ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            .padding(.horizontal, 6)
            .frame(width: Self.cell - 6, height: 30)
            .background(selected ? AnyShapeStyle(Color(.systemBackground)) : AnyShapeStyle(Color(.tertiarySystemFill)),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(color, lineWidth: 1.5) }
            }

            Image(systemName: "tram.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(selected ? Color.white : color)
                .frame(width: 28, height: 28)
                .background(selected ? AnyShapeStyle(color) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)), in: Circle())
                .overlay { Circle().strokeBorder(selected ? Color(.secondarySystemGroupedBackground) : color, lineWidth: 2) }
        }
        // 열차 동그라미의 가운데가 선에 오도록 맞춘다.
        .padding(.top, Self.trackY - 14 - 5 - 30)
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
