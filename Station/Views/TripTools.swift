import SwiftUI

struct TripTools: View {
    let tracker: TripTracker
    @State private var finding = false
    @State private var position = 0
    @State private var status = Train.Status.departed

    private var leg: Leg { tracker.leg }
    private var station: Int { leg.path[min(position, leg.stops)] }
    private var name: String { leg.line.stations[station] }

    var body: some View {
        VStack(spacing: 12) {
            if tracker.boarded && (tracker.simple || tracker.sleeping) { countdown }
            if tracker.simple {
                simpleControls
            } else if !tracker.boarded {
                Button(finding ? "열차 찾기 닫기" : "이미 탑승한 열차 찾기") { finding.toggle() }
                    .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                if finding {
                    stationPicker
                    onBoardSearch
                }
            }
            if tracker.sleeping || tracker.canStartSleep(now: Date()) {
                Button(tracker.sleeping ? "깨어 있어요 · 수면 모드 끄기" : "수면 모드 켜기") {
                    tracker.setSleeping(!tracker.sleeping, now: Date())
                }.buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                if tracker.sleeping {
                    Text("매 역 알림은 잠시 쉽니다. 예상 도착 3정거장 전과 1정거장 전, 45초 전과 20초 전에 알립니다. 기본 알림과 겹치는 정거장은 건너뜁니다. 무음·집중 모드에서는 소리가 나지 않을 수 있어요.").note()
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal)
        .onAppear { if tracker.simple { position = max(0, leg.stops - tracker.stopsToLegEnd) } }
    }

    @ViewBuilder
    private var countdown: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            let left = tracker.timeLeft(now: tick.date)
            VStack(spacing: 6) {
                Text("\(leg.destName)역 \(tracker.isLastLeg ? "하차" : "환승")까지 · 예상").eyebrow()
                Text(left > 0 ? String(format: "%d:%02d", left / 60, left % 60) : "역 이름을 확인하세요")
                    .font(Theme.font(.largeTitle).weight(Theme.displayWeight).monospacedDigit())
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                if left > 0 && !tracker.recovering {
                    Text("\(tracker.displayStops(now: tick.date))정거장 남음")
                        .font(Theme.font(.title3).weight(Theme.detailWeight))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .colorBlock(Theme.blockArrival)
        }
    }

    @ViewBuilder
    private var simpleControls: some View {
        Text("실시간 지연과 급행은 반영되지 않아요. 각 구간에서 열차가 출발할 때 눌러 주세요.").note()
        stationPicker
        Button(position == 0 && !tracker.boarded ? "지금 출발" : "\(name)역 출발로 맞추기") {
            tracker.depart(at: position, now: Date())
        }.buttonStyle(PillButtonStyle(kind: .primary))
        if tracker.boarded {
            Button("\(leg.destName)역에 도착했어요") { tracker.confirmArrival() }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
        }
    }

    @ViewBuilder
    private var onBoardSearch: some View {
        Picker("열차 상태", selection: $status) {
            ForEach([Train.Status.approaching, .arrived, .departed], id: \.self) { Text($0.text) }
        }.pickerStyle(.segmented)
        let matches = tracker.matches(station: station, status: status, now: Date())
        if matches.isEmpty {
            Text("조건에 맞는 열차가 없어요. 역과 상태를 확인하거나 다음 갱신을 기다려 주세요.").note()
        }
        ForEach(matches) { train in
            Button("\(train.terminus)행 · \(train.id)\(train.isExpress ? " 급행" : "")") {
                if tracker.matches(station: station, status: status, now: Date()).contains(train) {
                    tracker.selectTrain(train.id, alreadyOnBoard: true)
                }
            }.buttonStyle(PillButtonStyle(kind: .primary))
        }
    }

    private var stationPicker: some View {
        Menu {
            ForEach(0..<(tracker.simple ? leg.stops : leg.stops + 1), id: \.self) { i in
                Button(leg.line.stations[leg.path[i]]) { position = i }
            }
        } label: {
            Label("현재 역 · \(name)", systemImage: "chevron.up.chevron.down")
        }
        .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
    }
}
