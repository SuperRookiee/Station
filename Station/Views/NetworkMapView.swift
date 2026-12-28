import SwiftUI

/// 전체 노선도. 2호선을 원으로 두고 나머지 노선을 가로·세로·대각선으로 이은 도식이다 (실제 위치가 아니다).
/// 끌어서 옮기고, 두 손가락이나 단추로 확대하며, 역을 누르면 그 역까지 안내를 시작할 수 있다.
/// 역이 어디 있는지 모르면 위쪽의 찾기 단추로 이름을 넣어 그 역으로 간다.
struct NetworkMapView: View {
    let prepare: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model
    /// 지도 아래의 안내 글을 닫았는지. 한 번 읽으면 되는 글이라 닫으면 다시 보이지 않는다.
    @AppStorage("mapNoteClosed") private var noteClosed = false
    /// 테마나 글꼴, 화면 모드가 바뀌면 다시 그리도록 읽어 둔다.
    @Environment(\.themeStyle) private var themeStyle
    @Environment(\.themeFont) private var themeFont
    @Environment(\.colorScheme) private var colorScheme
    /// 노선도 좌표 1(이웃한 역 사이쯤)이 화면에서 몇 포인트인지. 0이면 아직 처음 위치를 잡지 않은 것이다.
    @State private var scale: CGFloat = 0
    /// 화면 가운데에 놓인 곳 (노선도 좌표)
    @State private var focus: CGPoint = .zero
    @State private var drag: (focus: CGPoint, translation: CGSize)?
    @State private var pinch: (scale: CGFloat, focus: CGPoint)?
    /// 강조해서 볼 노선 이름. 고르면 나머지 노선은 흐리게 그린다.
    @State private var highlighted: String?
    /// 누른 역
    @State private var selected: String?
    @State private var zoomTask: Task<Void, Never>?
    /// 역 이름으로 찾는 화면을 올렸는지
    @State private var searching = false
    private let map = NetworkMap.shared

    private static let startScale: CGFloat = 30   // 화면 너비에 역 열세 개쯤
    private static let maxScale: CGFloat = 90
    private static let allStopsScale: CGFloat = 9
    private static let mainStopsScale: CGFloat = 3
    /// 이 배율부터 환승역과 종점이 아닌 역에도 이름을 적는다.
    private static let allLabelsScale: CGFloat = 20

    var body: some View {
        let departure = model.departure
        GeometryReader { geo in
            Canvas { context, size in
                draw(&context, size: size, departure: departure)
            }
            .overlay {
                if let selected, let stop = map.stop(named: selected), !reduceMotion {
                    Circle()
                        .stroke((stop.lines.first { $0.name == highlighted } ?? stop.lines.first)?.color ?? Theme.ink, lineWidth: 2)
                        .frame(width: 44, height: 44)
                        .keyframeAnimator(initialValue: CGFloat(0.25), repeating: false) { content, scale in
                            content.scaleEffect(scale).opacity(Double(1 - scale))
                        } keyframes: { _ in
                            MoveKeyframe(0.25)
                            CubicKeyframe(1, duration: 0.45)
                        }
                        .id(selected)
                        .position(x: geo.size.width / 2 + (stop.point.x - focus.x) * scale,
                                  y: geo.size.height / 2 + (stop.point.y - focus.y) * scale)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .gesture(panGesture(in: geo.size).simultaneously(with: pinchGesture(in: geo.size)))
            .simultaneousGesture(tapGesture(in: geo.size))
            .accessibilityElement()
            .accessibilityLabel("지하철 노선도")
            .accessibilityHint("끌어서 옮기고 두 손가락으로 벌려 확대합니다. 역 이름으로 찾으려면 위쪽의 역 찾기 단추를 쓰세요.")
            .overlay(alignment: .bottomTrailing) { controls(in: geo.size) }
            .onAppear {
                if scale == 0 { showDeparture(in: geo.size) }
            }
        }
        .background(Theme.canvas)
        .safeAreaInset(edge: .top, spacing: 0) { lineChips }
        .sensoryFeedback(.selection, trigger: selected) { _, next in next != nil }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer.animation(.easeOut(duration: 0.2), value: selected) }
        .onDisappear { zoomTask?.cancel() }
        .navigationTitle("노선도")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { searching = true } label: { Image(systemName: "magnifyingglass") }
                    .foregroundStyle(Theme.ink)
                    .accessibilityLabel("역 찾기")
            }
        }
        .sheet(isPresented: $searching) {
            NavigationStack {
                StationSearchView(title: "역 찾기", prompt: "역 이름 또는 초성") { station in
                    searching = false
                    show(station)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("닫기") { searching = false }.barButtonText()
                    }
                }
            }
            .preferredColorScheme(model.settings.colorScheme)
        }
    }

    // MARK: 그리기

    private func draw(_ context: inout GraphicsContext, size: CGSize, departure: String?) {
        guard scale > 0 else { return }
        let scale = scale, focus = focus
        func at(_ p: CGPoint) -> CGPoint {
            CGPoint(x: size.width / 2 + (p.x - focus.x) * scale, y: size.height / 2 + (p.y - focus.y) * scale)
        }
        let visible = CGRect(origin: .zero, size: size).insetBy(dx: -30, dy: -30)
        // 같은 범위를 노선도 좌표로 옮긴 것. 화면 밖의 선은 화면 좌표로 바꾸기 전에 걸러 낸다.
        let visibleInMap = CGRect(x: focus.x + (visible.minX - size.width / 2) / scale, y: focus.y + (visible.minY - size.height / 2) / scale,
                                  width: visible.width / scale, height: visible.height / scale)
        // 전체를 한 화면에 볼 때는 역이 촘촘하므로 선과 점을 가늘게 해서 뭉치지 않게 한다.
        let width = min(max(scale * 0.16, 1.2), 6.5)

        // 노선. 강조한 노선이 있으면 나머지를 먼저 흐리게 깔고 그 위에 그린다.
        for pass in 0..<2 {
            for track in map.tracks {
                let isOn = highlighted == nil || track.line.name == highlighted
                guard highlighted == nil ? pass == 0 : (pass == 1) == isOn else { continue }
                var path = Path()
                for segment in track.segments {
                    // 가로나 세로로 곧은 선은 네모의 한쪽 길이가 0이라 `intersects`로는 겹침을 알 수 없다.
                    let box = segment.box
                    guard box.maxX >= visibleInMap.minX, box.minX <= visibleInMap.maxX,
                          box.maxY >= visibleInMap.minY, box.minY <= visibleInMap.maxY else { continue }
                    let points = segment.points
                    if segment.of > 1 {
                        // 같은 구간을 지나는 노선끼리 나란히 보이도록 옆으로 비킨다. 꺾이는 구간은 토막마다 따로 비킨다.
                        let shift = (CGFloat(segment.slot) - CGFloat(segment.of - 1) / 2) * (width + 1)
                        for i in 1..<points.count {
                            let p = at(points[i - 1]), q = at(points[i])
                            let dx = q.x - p.x, dy = q.y - p.y, length = max(hypot(dx, dy), 0.001)
                            let ox = -dy / length * shift, oy = dx / length * shift
                            path.move(to: CGPoint(x: p.x + ox, y: p.y + oy))
                            path.addLine(to: CGPoint(x: q.x + ox, y: q.y + oy))
                        }
                    } else {
                        path.move(to: at(points[0]))
                        for i in 1..<points.count { path.addLine(to: at(points[i])) }
                    }
                }
                context.stroke(path, with: .color(track.line.color.opacity(isOn ? 1 : 0.16)),
                               style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
        }

        // 역. 눌렀거나 출발역인 곳을 먼저 놓아 이름표가 밀리지 않게 한다.
        let leadNames = [selected, departure].compactMap { $0 }
        let lead = leadNames.compactMap(map.stop(named:))
        let base = min(max(scale * 0.11, 1.1), 4.5)
        var shown: [(stop: NetworkMap.Stop, at: CGPoint, radius: CGFloat, isLead: Bool)] = []
        var blocked: [CGRect] = []
        for (stop, isLead) in lead.map({ ($0, true) }) + map.stops.map({ ($0, false) }) {
            if !isLead {
                guard !leadNames.contains(stop.name), isShown(stop) else { continue }
            }
            let p = at(stop.point)
            guard visible.contains(p) else { continue }
            let radius = stop.isTransfer ? base + min(1.5, base * 0.5) : base
            shown.append((stop, p, radius, isLead))
            blocked.append(CGRect(x: p.x - radius - 1, y: p.y - radius - 1, width: radius * 2 + 2, height: radius * 2 + 2))
        }
        for item in shown {
            let stop = item.stop, r = item.radius
            let dot = Path(ellipseIn: CGRect(x: item.at.x - r, y: item.at.y - r, width: r * 2, height: r * 2))
            let lineColor = (stop.lines.first { $0.name == highlighted } ?? stop.lines.first)?.color ?? Theme.ink
            context.fill(dot, with: .color(stop.name == selected ? Theme.ink : Theme.canvas))
            context.stroke(dot, with: .color(stop.isTransfer || stop.name == selected ? Theme.ink : lineColor),
                           lineWidth: min(stop.isTransfer ? 1.8 : 1.6, base * 0.6))
            if stop.name == departure {
                let ring = r + 4
                context.stroke(Path(ellipseIn: CGRect(x: item.at.x - ring, y: item.at.y - ring, width: ring * 2, height: ring * 2)),
                               with: .color(Theme.tint), lineWidth: 2.5)
            }
        }

        // 이름표. 먼저 놓인 이름표나 다른 역의 점과 겹치면 다른 자리를 찾아보고, 없으면 적지 않는다.
        var placed: [CGRect] = []
        for (index, item) in shown.enumerated() {
            let stop = item.stop
            guard item.isLead || stop.isTransfer || stop.isTerminal || scale >= Self.allLabelsScale else { continue }
            let labelSize = Self.labelSize(stop.name)
            let gap = item.radius + (stop.name == departure ? 7 : 3)
            let p = item.at
            let candidates = [
                CGRect(x: p.x + gap, y: p.y - labelSize.height / 2, width: labelSize.width, height: labelSize.height),
                CGRect(x: p.x - gap - labelSize.width, y: p.y - labelSize.height / 2, width: labelSize.width, height: labelSize.height),
                CGRect(x: p.x - labelSize.width / 2, y: p.y + gap, width: labelSize.width, height: labelSize.height),
                CGRect(x: p.x - labelSize.width / 2, y: p.y - gap - labelSize.height, width: labelSize.width, height: labelSize.height),
            ]
            let free = candidates.first { rect in
                !placed.contains { $0.intersects(rect) }
                    && !blocked.enumerated().contains { $0.offset != index && $0.element.intersects(rect) }
            }
            guard let rect = free ?? (item.isLead ? candidates[0] : nil) else { continue }
            placed.append(rect)
            context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Theme.canvas.opacity(0.82)))
            context.draw(Text(stop.name)
                            .font(Theme.font(size: Self.labelFontSize, weight: item.isLead ? .bold : .medium))
                            .foregroundStyle(Theme.ink),
                         at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
        }
    }

    private static let labelFontSize: CGFloat = 12

    /// 이름표가 차지할 자리의 어림 크기. 글자를 하나하나 재지 않고 글자 수로 셈한다.
    private static func labelSize(_ name: String) -> CGSize {
        let units = name.unicodeScalars.reduce(CGFloat(0)) { $0 + ($1.isASCII ? 0.62 : 1.0) }
        return CGSize(width: units * labelFontSize + 8, height: labelFontSize + 6)
    }

    /// 지금 배율과 강조한 노선에서 이 역의 점을 그리는지. 누를 수 있는 역도 이것으로 정한다.
    private func isShown(_ stop: NetworkMap.Stop) -> Bool {
        if let highlighted, !stop.lines.contains(where: { $0.name == highlighted }) { return false }
        return scale >= (stop.isTransfer || stop.isTerminal ? Self.mainStopsScale : Self.allStopsScale)
    }

    // MARK: 움직이기

    private func panGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                // 두 손가락으로 확대하는 동안에는 옮기지 않는다. 확대가 끝난 뒤에는 그때의 자리에서 다시 잰다.
                guard pinch == nil, scale > 0 else { return }
                zoomTask?.cancel()
                let start = drag ?? (focus, value.translation)
                drag = start
                focus = clamped(CGPoint(x: start.focus.x - (value.translation.width - start.translation.width) / scale,
                                        y: start.focus.y - (value.translation.height - start.translation.height) / scale))
            }
            .onEnded { _ in drag = nil }
    }

    private func pinchGesture(in size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard scale > 0 else { return }
                zoomTask?.cancel()
                let start = pinch ?? (scale, focus)
                pinch = start
                drag = nil
                // 손가락 사이에 있던 곳이 제자리에 머물게 한다.
                let anchor = CGPoint(x: value.startLocation.x - size.width / 2, y: value.startLocation.y - size.height / 2)
                let next = clamped(scale: start.scale * value.magnification, in: size)
                scale = next
                focus = clamped(CGPoint(x: start.focus.x + anchor.x / start.scale - anchor.x / next,
                                        y: start.focus.y + anchor.y / start.scale - anchor.y / next))
            }
            .onEnded { _ in
                pinch = nil
                drag = nil
            }
    }

    private func tapGesture(in size: CGSize) -> some Gesture {
        SpatialTapGesture(count: 2)
            .onEnded { zoom(by: 2, around: $0.location, in: size) }
            .exclusively(before: SpatialTapGesture().onEnded { value in
                guard scale > 0 else { return }
                zoomTask?.cancel()
                let point = CGPoint(x: focus.x + (value.location.x - size.width / 2) / scale,
                                    y: focus.y + (value.location.y - size.height / 2) / scale)
                selected = map.stop(nearest: point, within: 24 / scale, where: isShown)?.name
            })
    }

    private func zoom(by factor: CGFloat, around location: CGPoint? = nil, in size: CGSize) {
        guard scale > 0 else { return }
        let anchor = location.map { CGPoint(x: $0.x - size.width / 2, y: $0.y - size.height / 2) } ?? .zero
        zoomTask?.cancel()
        let start = scale
        let next = clamped(scale: start * factor, in: size)
        let point = CGPoint(x: focus.x + anchor.x / start, y: focus.y + anchor.y / start)
        // 그리는 좌표와 누르는 좌표가 같도록 확대 중에도 실제 배율을 바꾼다.
        func update(_ value: CGFloat) {
            scale = value
            focus = clamped(CGPoint(x: point.x - anchor.x / value, y: point.y - anchor.y / value))
        }
        guard !reduceMotion, next != start else { return update(next) }
        zoomTask = Task { @MainActor in
            let began = CACurrentMediaTime()
            while !Task.isCancelled {
                let t = min(1, (CACurrentMediaTime() - began) / 0.22)
                update(start + (next - start) * CGFloat(t * (2 - t)))
                if t == 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    /// 모든 역이 한 화면에 들어오는 배율
    private func fitScale(in size: CGSize) -> CGFloat {
        guard map.bounds.width > 0, map.bounds.height > 0, size.width > 0, size.height > 0 else { return Self.startScale }
        return min(size.width / map.bounds.width, size.height / map.bounds.height) * 0.92
    }

    private func clamped(scale: CGFloat, in size: CGSize) -> CGFloat {
        min(max(scale, fitScale(in: size) * 0.8), Self.maxScale)
    }

    /// 가운데가 역이 있는 범위를 벗어나지 않게 한다.
    private func clamped(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, map.bounds.minX), map.bounds.maxX), y: min(max(point.y, map.bounds.minY), map.bounds.maxY))
    }

    /// 출발역을 가운데에 놓는다. 출발역이 없으면 2호선 원의 가운데(서울 도심)를 보여 준다.
    private func showDeparture(in size: CGSize) {
        zoomTask?.cancel()
        focus = model.departure.flatMap(map.stop(named:))?.point ?? .zero
        scale = clamped(scale: max(scale, Self.startScale), in: size)
    }

    /// 이름으로 찾은 역을 가운데에 놓고 누른 것으로 한다.
    private func show(_ station: String) {
        // 노선마다 이름이 다른 환승역은 노선도에 적힌 이름으로 찾는다.
        guard let stop = map.stop(named: station) ?? map.stops.first(where: { SubwayLine.transferKey($0.name) == SubwayLine.transferKey(station) }) else { return }
        zoomTask?.cancel()
        // 강조한 노선에 없는 역이면 강조를 풀어야 그 역의 점이 보인다.
        if let highlighted, !stop.lines.contains(where: { $0.name == highlighted }) { self.highlighted = nil }
        focus = stop.point
        // 멀리서 보던 중이면 역 이름이 읽힐 만큼 당긴다.
        scale = min(max(scale, Self.startScale), Self.maxScale)
        selected = stop.name
    }

    private func showAll(in size: CGSize) {
        zoomTask?.cancel()
        focus = CGPoint(x: map.bounds.midX, y: map.bounds.midY)
        scale = fitScale(in: size)
    }

    // MARK: 둘레의 단추

    private func controls(in size: CGSize) -> some View {
        VStack(spacing: 10) {
            Button { zoom(by: 1.6, in: size) } label: { Image(systemName: "plus") }
                .accessibilityLabel("확대")
            Button { zoom(by: 1 / 1.6, in: size) } label: { Image(systemName: "minus") }
                .accessibilityLabel("축소")
            Button { showDeparture(in: size) } label: { Image(systemName: "scope") }
                .accessibilityLabel(model.departure == nil ? "서울 가운데 보기" : "출발역 보기")
            Button { showAll(in: size) } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                .accessibilityLabel("전체 보기")
        }
        .buttonStyle(CircleIconButtonStyle(size: 44))
        .padding(4)
        .background(Theme.canvas.opacity(0.9), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        .padding(.trailing, 12)
        .padding(.bottom, 12)
    }

    private var lineChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(map.tracks, id: \.line.name) { track in
                    let line = track.line
                    let isOn = highlighted == line.name
                    Button {
                        highlighted = isOn ? nil : line.name
                        // 강조한 노선에 없는 역을 눌러 둔 채로 두지 않는다.
                        if let selected, let stop = map.stop(named: selected), !isOn,
                           !stop.lines.contains(where: { $0.name == line.name }) {
                            self.selected = nil
                        }
                    } label: {
                        Text(line.name)
                            .font(Theme.font(.footnote).weight(.semibold))
                            .foregroundStyle(line.onBadge)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(line.badgeColor, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: isOn ? 2.5 : 0))
                            .opacity(highlighted == nil || isOn ? 1 : 0.35)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel(line.name)
                    .accessibilityHint(isOn ? "다시 누르면 모든 노선을 보여 줍니다" : "이 노선만 또렷하게 보여 줍니다")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
        }
        .background(Theme.canvas)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    @ViewBuilder
    private var footer: some View {
        if let name = selected, let stop = map.stop(named: name) {
            let isDeparture = name == model.departure
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(Theme.font(.title3).weight(Theme.displayWeight))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    ForEach(stop.lines) { LineBadge(line: $0, compact: true) }
                    Spacer(minLength: 8)
                    Button { selected = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(CircleIconButtonStyle(size: 32))
                        .accessibilityLabel("닫기")
                }
                HStack(spacing: 10) {
                    Button(isDeparture ? "지금 출발역" : "출발역으로") {
                        model.departure = name
                        model.departureIsAuto = false
                    }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                    .disabled(isDeparture)
                    Button("여기까지 안내") { prepare(name) }
                        .buttonStyle(PillButtonStyle(feedback: .impact(weight: .heavy)))
                        .disabled(isDeparture)
                }
            }
            .padding(16)
            .cardBackground(Theme.row)
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Theme.canvas)
        } else if !noteClosed {
            HStack(alignment: .top, spacing: 8) {
                Text("역을 누르면 출발역으로 정하거나 그 역까지 안내를 시작할 수 있습니다. 보기 쉽게 다시 놓은 노선도라 역의 위치와 거리는 실제와 다릅니다.")
                    .note()
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { noteClosed = true }
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(CircleIconButtonStyle(size: 32))
                .accessibilityLabel("안내 닫기")
            }
            .padding(.leading, 20)
            .padding(.trailing, 16)
            .padding(.vertical, 8)
            .background(Theme.canvas)
        }
    }
}
