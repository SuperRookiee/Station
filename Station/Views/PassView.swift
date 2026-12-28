import SwiftUI

/// 내 승차권: 지금까지의 탑승 기록과 즐겨찾기 경로를 모아 둔 화면.
/// 둘 다 앱을 어떻게 맞출지가 아니라 내가 어디를 다니는지에 관한 것이라 설정에서 떼어 따로 둔다.
struct PassView: View {
    @Environment(AppModel.self) private var model
    @State private var editingFavorite: FavoriteRoute?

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
                CardRows {
                    ForEach(model.favorites) { route in
                        Button {
                            editingFavorite = route
                        } label: {
                            HStack {
                                SettingLabel(icon: route.alarmSummary == nil ? "star.fill" : "alarm.fill", color: Theme.blockArrival,
                                             title: route.title, subtitle: route.detail)
                                Spacer(minLength: 8)
                                Text("편집")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                        .foregroundStyle(Theme.ink)
                        .swipeActions(edge: .trailing) {
                            Button("지우기", systemImage: "trash", role: .destructive) { model.deleteFavorite(route) }
                        }
                    }
                    Button {
                        editingFavorite = FavoriteRoute(from: "", to: "")
                    } label: {
                        SettingLabel(icon: "plus", color: Theme.blockDone, title: "경로 추가", subtitle: "정해진 시각에 알림도 걸 수 있습니다")
                    }
                    .foregroundStyle(Theme.ink)
                }
            } header: {
                Text("즐겨찾기 경로").eyebrow()
            } footer: {
                Text("홈의 즐겨찾기와 단축어가 이 경로로 안내를 시작합니다. 왼쪽으로 밀면 지울 수 있습니다.").note()
            }
        }
        .cardList()
        .navigationTitle("내 승차권")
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
                TicketBarcode()
                    .frame(height: 34)
                Text(log.remark)
                    .font(Theme.font(.subheadline).weight(.semibold))
                    .fixedSize()
            }
        }
        .foregroundStyle(Theme.onBlock)
    }
}
