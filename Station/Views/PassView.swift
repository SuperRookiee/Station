import SwiftUI

/// 내 경로: 지금까지의 탑승 기록과 즐겨찾기 경로를 모아 둔 화면.
/// 둘 다 앱을 어떻게 맞출지가 아니라 내가 어디를 다니는지에 관한 것이라 설정에서 떼어 따로 둔다.
struct PassView: View {
    @Environment(AppModel.self) private var model
    @State private var editingFavorite: FavoriteRoute?
    /// 즐겨찾기의 순서를 바꾸는 중인지. 그동안에는 줄마다 끄는 손잡이가 보인다.
    @State private var reordering = false
    /// 순서를 바꾼 횟수
    @State private var orderChanges = 0

    var body: some View {
        List {
            Section {
                pass
                    .padding(.horizontal, -CardSlice.overhang)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            Section {
                // 줄을 끌어 순서를 바꿀 수 있게 `CardRows`에 넣지 않고 줄마다 카드 토막을 직접 깐다.
                // (`CardRows`는 내용물을 줄 단위로 풀어 다시 늘어놓아서 `onMove`가 먹지 않는다.)
                ForEach(Array(model.favorites.enumerated()), id: \.element.id) { index, route in
                    Button {
                        editingFavorite = route
                    } label: {
                        HStack {
                            SettingLabel(icon: route.alarmSummary == nil ? "star.fill" : "alarm.fill", color: Theme.blockArrival,
                                         title: route.title, subtitle: route.detail)
                            Spacer(minLength: 8)
                            if !reordering {
                                Text("편집")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                    }
                    .foregroundStyle(Theme.ink)
                    .swipeActions(edge: .trailing) {
                        Button("지우기", systemImage: "trash", role: .destructive) { model.deleteFavorite(route) }
                    }
                    .cardRow(top: index == 0, bottom: false)
                    // 목록은 끌어 옮긴 줄의 바탕을 다시 그리지 않아서, 맨 윗줄의 둥근 모서리가 옮겨 간 줄에 그대로 남는다.
                    // 순서가 바뀔 때마다 줄을 새 줄로 여기게 해서 바탕을 다시 그리게 한다.
                    .id("\(route.id) \(orderChanges)")
                }
                .onMove { offsets, destination in
                    guard let from = offsets.first else { return }
                    // 시스템은 옮기기 전의 자리로 알려 주므로, 뒤로 옮길 때는 빠진 한 칸을 뺀다.
                    model.moveFavorite(model.favorites[from], to: destination > from ? destination - 1 : destination)
                    orderChanges += 1
                }
                Button {
                    editingFavorite = FavoriteRoute(from: "", to: "")
                } label: {
                    SettingLabel(icon: "plus", color: Theme.blockDone, title: "경로 추가", subtitle: "정해진 시각에 알림도 걸 수 있습니다")
                }
                .foregroundStyle(Theme.ink)
                .cardRow(top: model.favorites.isEmpty, bottom: true)
            } header: {
                HStack {
                    Text("즐겨찾기 경로").eyebrow()
                    Spacer()
                    if model.favorites.count > 1 {
                        Button {
                            withAnimation(.snappy) { reordering.toggle() }
                        } label: {
                            Text(reordering ? "완료" : "순서 바꾸기").headerPill()
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .pillAtCardEdge()
                .padding(.bottom, 4)
            } footer: {
                Text("홈의 승차권과 단축어가 이 경로로 안내를 시작합니다. 홈에서는 이 순서로 겹치고, 지금 탈 만한 경로가 맨 앞에 옵니다. 줄을 길게 눌러 끌면 순서를 바꿀 수 있고, 왼쪽으로 밀면 지울 수 있습니다.").note()
            }
        }
        .environment(\.editMode, .constant(reordering ? .active : .inactive))
        .cardList()
        .navigationTitle("내 경로")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingFavorite) { route in
            FavoriteEditView(route: route)
                .preferredColorScheme(model.settings.colorScheme)
        }
    }

    /// 지금까지 이 앱으로 다닌 것을 한 장에 적은 승차권. 이 화면의 색 판이다.
    /// 홈과 안내 화면의 승차권과 같은 모양에, 경로 대신 지나온 역과 도착·환승 횟수를 적는다.
    /// 설정은 바로 아래 목록에서 보이므로 되풀이하지 않고, 열어 볼 때마다 조금씩 늘어나는 숫자를 둔다.
    private var pass: some View {
        let log = model.rideLog
        return TicketCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    AppMark(size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("탑승 기록").eyebrow()
                        Text("스테이션")
                            .font(Theme.font(.title2).weight(Theme.displayWeight))
                            .tracking(-0.4)
                    }
                    Spacer(minLength: 8)
                    if let since = log.since {
                        Text("\(since.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits)))부터").eyebrow()
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("지나온 역").eyebrow()
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(log.stations.formatted())
                            .font(Theme.font(.largeTitle).weight(.bold))
                            .tracking(-1)
                            .contentTransition(.numericText())
                        Text("역")
                            .font(Theme.font(.title3).weight(Theme.detailWeight))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("지나온 역 \(log.stations)역")
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                    GridRow {
                        TicketField(title: "도착", value: "\(log.trips.formatted())번")
                        TicketField(title: "환승", value: "\(log.transfers.formatted())번")
                        TicketField(title: "탄 시간", value: log.durationText)
                    }
                }
            }
        } stub: {
            HStack(spacing: 16) {
                // 탄 횟수가 늘 때마다 무늬가 바뀐다.
                TicketBarcode(seed: "pass-\(log.trips)")
                    .frame(height: 34)
                Text(log.remark)
                    .font(Theme.font(.subheadline).weight(.semibold))
                    .fixedSize()
            }
        }
        .foregroundStyle(Theme.onBlock)
    }
}
