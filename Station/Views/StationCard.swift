import SwiftUI

/// 목록에서 역 하나를 보여 주는 줄. 노선은 색 배지로 보인다.
struct StationRow: View {
    let name: String
    /// 역 이름 앞에 붙일 작은 아이콘 (최근 기록 등)
    var icon: String?

    var body: some View {
        let lines = StationDirectory.lines(of: name)
        // 노선이 많은 환승역은 이름 옆에 다 들어가지 않으므로 아래 줄로 내린다.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title
                Spacer(minLength: 8)
                badges(lines)
            }
            VStack(alignment: .leading, spacing: 6) {
                title
                badges(lines)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(lines.map(\.name).joined(separator: ", "))")
    }

    private var title: some View {
        HStack(spacing: 10) {
            if let icon {
                Image(systemName: icon)
                    .foregroundStyle(Theme.ink)
            }
            Text(name)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
    }

    private func badges(_ lines: [SubwayLine]) -> some View {
        HStack(spacing: 4) {
            ForEach(lines) { LineBadge(line: $0, compact: true) }
        }
    }
}

struct LineBadge: View {
    let line: SubwayLine
    /// 좁은 곳에 쓰는 작은 크기
    var compact = false

    var body: some View {
        let size: CGFloat = compact ? 20 : 26
        Text(line.badge)
            .font(Theme.font(compact ? .caption2 : .caption).bold())
            .foregroundStyle(line.onBadge)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, line.badge.count > 1 ? (compact ? 6 : 8) : 0)
            .frame(minWidth: size, minHeight: size)
            .background(line.badgeColor, in: Capsule())
            .accessibilityLabel(line.name)
    }
}

/// 검색어에 맞는 역 목록.
struct StationResults: View {
    let query: String
    /// 목록에서 뺄 역 (도착역을 고를 때의 출발역)
    var exclude: String?
    let onSelect: (String) -> Void
    @Environment(AppModel.self) private var model

    private var isBlank: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let results = StationDirectory.search(query).filter { $0.name != exclude }
        List {
            if isBlank {
                // 아무것도 넣지 않았을 때는 고를 만한 역부터 보여 준다.
                let nearby = model.nearby.filter { $0 != exclude }
                let recents = model.recents.filter { $0 != exclude && !nearby.contains($0) }
                let favorites = model.favoriteStations.filter { $0 != exclude && !nearby.contains($0) && !recents.contains($0) }
                group("가까운 역", symbol: "location.fill", nearby)
                group("최근", symbol: "clock", recents)
                group("즐겨찾기", symbol: "star.fill", favorites)
                Section {
                    rows(results.map(\.name))
                } header: {
                    if !(nearby.isEmpty && recents.isEmpty && favorites.isEmpty) { Text("모든 역").eyebrow() }
                }
            } else {
                rows(results.map(\.name))
            }
        }
        .listStyle(.plain)
        .listRowSeparatorTint(Theme.hairline)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .overlay {
            if results.isEmpty {
                ContentUnavailableView("찾는 역이 없어요", systemImage: "magnifyingglass",
                                       description: Text("‘\(query)’와 맞는 역이 없습니다. 역 이름의 일부나 초성(예: ㄱㄴ)으로 찾아보세요."))
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .task { await model.refreshNearby() }
    }

    @ViewBuilder
    private func group(_ title: String, symbol: String, _ names: [String]) -> some View {
        if !names.isEmpty {
            Section {
                rows(names)
            } header: {
                Label(title, systemImage: symbol)
                    .eyebrow()
            }
        }
    }

    private func rows(_ names: [String]) -> some View {
        ForEach(names, id: \.self) { name in
            Button {
                onSelect(name)
            } label: {
                StationRow(name: name)
            }
            .listRowBackground(Theme.canvas)
        }
    }
}

/// 전 노선의 역을 이름으로 찾는 화면. 출발역·경유역·즐겨찾기 선택에 함께 쓴다.
struct StationSearchView: View {
    let title: String
    let prompt: String
    var exclude: String?
    let onSelect: (String) -> Void
    @State private var query = ""
    @State private var searching = false

    /// 역을 골랐을 때. 검색 칸을 먼저 닫고, 그 다음 차례에 넘긴다.
    /// 검색 칸과 자판이 열린 채로, 또는 닫는 것과 한꺼번에 이 화면이 내려가면
    /// 돌아간 화면에 검색 칸이 남거나, 숨겨 둔 위쪽 막대가 되살아나 그 자리가 비어 보인다.
    private func choose(_ station: String) {
        searching = false
        Task { @MainActor in onSelect(station) }
    }

    var body: some View {
        StationResults(query: query, exclude: exclude, onSelect: choose)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, isPresented: $searching, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
            .autocorrectionDisabled()
            .onSubmit(of: .search) {
                // 결과가 하나뿐이면 바로 고른다.
                let results = StationDirectory.search(query).filter { $0.name != exclude }
                if results.count == 1 { choose(results[0].name) }
            }
            .task {
                // 화면이 다 뜬 뒤에 검색 칸을 열어야 자판이 올라온다.
                try? await Task.sleep(for: .milliseconds(350))
                searching = true
            }
    }
}
