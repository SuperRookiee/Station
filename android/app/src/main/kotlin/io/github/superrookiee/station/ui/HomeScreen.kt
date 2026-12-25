package io.github.superrookiee.station.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.Screen
import io.github.superrookiee.station.model.StationDirectory

@Composable
fun HomeScreen(model: AppModel) {
    val p = LocalPalette.current
    val field = rememberTextFieldState()
    val query = field.text.toString()
    var searching by rememberSaveable { mutableStateOf(false) }
    val focus = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current

    fun closeSearch() {
        field.clearText()
        searching = false
        focusManager.clearFocus()
    }
    BackHandler(enabled = searching || query.isNotEmpty()) { closeSearch() }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        // 큰 제목 줄을 따로 두지 않고, 앱 아이콘과 이름을 막대 왼쪽에 적는다.
        Row(
            Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 20.dp).semantics(mergeDescendants = true) { heading() },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AppMark()
            Spacer(Modifier.width(9.dp))
            Label("스테이션", TextSize.title2, p.displayWeight, maxLines = 1)
        }
        SearchField(
            field, "도착역 검색",
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
            focusRequester = focus,
            onFocusChange = { if (it) searching = true },
        )
        if (searching || query.isNotEmpty()) {
            // 검색 칸에 글자를 넣으면 그 자리에서 도착역을 고른다.
            StationResults(query, model, exclude = model.departure) { station ->
                closeSearch()
                model.startTrip(station)
            }
        } else {
            HomeList(model, onSearchDestination = { focus.requestFocus() })
        }
    }
}

@Composable
private fun HomeList(model: AppModel, onSearchDestination: () -> Unit) {
    val p = LocalPalette.current
    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 32.dp),
    ) {
        // 어디서 어디로 갈지. 이 화면의 색 판이다.
        item(key = "route") {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(p.radiusLarge)).background(p.blockRoute)) {
                PlaceRow(Icons.Origin, "출발", model.departure, "출발역 선택") { model.stack.add(Screen.Search(Screen.SearchPurpose.DEPARTURE)) }
                HorizontalDivider(Modifier.padding(start = 54.dp), color = p.blockRule)
                PlaceRow(
                    Icons.Via, "경유", model.via, "경유역 추가",
                    onClear = if (model.via != null) ({ model.via = null }) else null,
                ) { model.stack.add(Screen.Search(Screen.SearchPurpose.VIA)) }
                HorizontalDivider(Modifier.padding(start = 54.dp), color = p.blockRule)
                PlaceRow(Icons.Place, "도착", null, "도착역 검색", onClick = onSearchDestination)
            }
            val note = when {
                model.departure == null -> "처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다."
                model.via != null -> "경유역은 이번 안내에만 쓰입니다."
                else -> null
            }
            if (note != null) Label(note, TextSize.footnote, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp))
        }

        item(key = "favorites") {
            SectionTitle("즐겨찾기", Modifier.padding(start = 16.dp, top = 26.dp, bottom = 10.dp).semantics { heading() })
            // 출발·도착이나 최근 목록처럼 카드 안에 넣어, 어디까지가 즐겨찾기인지 보이게 한다.
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(p.radiusLarge))
                    .background(p.row)
                    .horizontalScroll(rememberScrollState())
                    .padding(16.dp),
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                verticalAlignment = Alignment.Top,
            ) {
                for (station in model.favorites) {
                    val line = StationDirectory.lines(station).firstOrNull()
                    Shortcut(
                        title = station,
                        subtitle = line?.name,
                        background = line?.let { rgb(it.hex) } ?: Color.Gray,
                        description = "$station, 이 역까지 안내를 시작합니다",
                        onClick = { model.startTrip(station) },
                        menu = listOf("즐겨찾기에서 빼기" to { model.toggleFavorite(station) }),
                    ) {
                        val tint = if (line?.darkTextOnBadge == true) Color.Black else Color.White
                        if (line != null && line.badge.length <= 2) {
                            Label(line.badge, TextSize.title3, FontWeight.SemiBold, tint)
                        } else {
                            Icon(Icons.Train, contentDescription = null, tint = tint, modifier = Modifier.size(24.dp))
                        }
                    }
                }
                Shortcut(
                    title = "추가",
                    subtitle = null,
                    background = p.canvas,
                    description = "즐겨찾기에 역 추가",
                    onClick = { model.stack.add(Screen.Search(Screen.SearchPurpose.FAVORITE)) },
                ) {
                    Icon(Icons.Add, contentDescription = null, tint = p.ink, modifier = Modifier.size(24.dp))
                }
            }
            Label(
                "누르면 바로 안내를 시작합니다. 길게 누르면 뺄 수 있습니다.",
                TextSize.caption,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp),
            )
        }

        if (model.recents.isNotEmpty()) {
            item(key = "recents") {
                Row(
                    Modifier.fillMaxWidth().padding(start = 16.dp, top = 26.dp, bottom = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    SectionTitle("최근", Modifier.weight(1f).semantics { heading() })
                    HeaderPill("모두 지우기", Modifier.clip(CircleShape).clickable(role = Role.Button) { model.clearRecents() })
                }
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(p.radiusLarge)).background(p.row)) {
                    model.recents.forEachIndexed { i, station ->
                        if (i > 0) HorizontalDivider(Modifier.padding(start = 46.dp), color = p.hairline)
                        RecentRow(model, station)
                    }
                }
                Label(
                    "길게 누르면 지우거나 즐겨찾기에 넣을 수 있습니다.",
                    TextSize.caption,
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp),
                )
            }
        }

        val notice = when {
            model.keys.keyLooksWrong -> "개인 API 키에 쓸 수 없는 글자가 있습니다."
            model.keys.usesSampleKey -> "공개 샘플 키를 쓰고 있어 노선당 열차가 5대까지만 보입니다."
            else -> null
        }
        if (notice != null) {
            item(key = "notice") {
                Row(
                    Modifier
                        .padding(top = 26.dp)
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(p.radiusLarge))
                        .background(p.blockNotice)
                        .padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Info, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(22.dp))
                    Spacer(Modifier.width(12.dp))
                    Label(notice, TextSize.footnote, color = p.onBlock)
                }
            }
        }
    }
}

// 경로를 정하는 한 줄: 아이콘, 작은 이름표, 역 이름(없으면 할 일), 노선 배지.
// 정한 역은 굵게, 아직 정하지 않은 자리는 가늘게 적어 굵기로 구분한다.
@Composable
private fun PlaceRow(
    icon: ImageVector,
    title: String,
    value: String?,
    placeholder: String,
    onClear: (() -> Unit)? = null,
    onClick: () -> Unit,
) {
    val p = LocalPalette.current
    val lines = value?.let(StationDirectory::lines) ?: emptyList()
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = "$title, ${value ?: placeholder}" },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(24.dp))
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f).clearAndSetSemantics {}) {
                Eyebrow(title, color = p.onBlock)
                Spacer(Modifier.size(3.dp))
                Label(value ?: placeholder, TextSize.title3, if (value == null) p.detailWeight else FontWeight.SemiBold, p.onBlock, maxLines = 1)
            }
            Spacer(Modifier.width(8.dp))
            Row(Modifier.clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                lines.take(3).forEach { LineBadge(it, compact = true) }
            }
        }
        if (onClear != null) {
            Spacer(Modifier.width(8.dp))
            Box(
                Modifier.size(38.dp).clip(CircleShape).background(p.blockControl).clickable(role = Role.Button, onClick = onClear),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Close, contentDescription = "$title 지우기", tint = p.onBlock, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun RecentRow(model: AppModel, station: String) {
    var menu by remember { mutableStateOf(false) }
    Box {
        StationRow(
            station,
            Modifier
                .fillMaxWidth()
                .combinedClickable(
                    onClickLabel = "이 역까지 안내를 시작합니다",
                    onLongClickLabel = "더 보기",
                    onLongClick = { menu = true },
                    onClick = { model.startTrip(station) },
                )
                .padding(horizontal = 16.dp, vertical = 14.dp),
            icon = Icons.Clock,
        )
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(
                text = { Label(if (model.isFavorite(station)) "즐겨찾기 해제" else "즐겨찾기") },
                onClick = { menu = false; model.toggleFavorite(station) },
            )
            DropdownMenuItem(text = { Label("지우기") }, onClick = { menu = false; model.removeRecent(station) })
        }
    }
}

// 동그란 바로 가기 하나: 동그라미, 그 아래 이름과 작은 설명. 길게 누르면 `menu`의 항목이 뜬다.
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Shortcut(
    title: String,
    subtitle: String?,
    background: Color,
    description: String,
    onClick: () -> Unit,
    menu: List<Pair<String, () -> Unit>> = emptyList(),
    symbol: @Composable () -> Unit,
) {
    val p = LocalPalette.current
    var open by remember { mutableStateOf(false) }
    Box {
        Column(
            Modifier
                .width(70.dp)
                .clip(RoundedCornerShape(p.radiusSmall))
                .combinedClickable(
                    role = Role.Button,
                    onLongClick = if (menu.isEmpty()) null else ({ open = true }),
                    onClick = onClick,
                )
                .semantics(mergeDescendants = true) { contentDescription = description },
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            // 카드 위에서 빈 동그라미의 테두리가 흐려지지 않게 가는 선을 두른다.
            Box(
                Modifier.size(60.dp).clip(CircleShape).background(background).border(1.dp, p.hairline, CircleShape),
                contentAlignment = Alignment.Center,
            ) { symbol() }
            Spacer(Modifier.size(7.dp))
            Label(title, TextSize.footnote, FontWeight.Medium, maxLines = 2, modifier = Modifier.clearAndSetSemantics {})
            if (subtitle != null) {
                Spacer(Modifier.size(2.dp))
                Label(subtitle, TextSize.caption2, maxLines = 1, modifier = Modifier.clearAndSetSemantics {})
            }
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            for ((label, action) in menu) {
                DropdownMenuItem(text = { Label(label) }, onClick = { open = false; action() })
            }
        }
    }
}
