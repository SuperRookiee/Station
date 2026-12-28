package io.github.superrookiee.station.ui

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.animation.animateContentSize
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
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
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
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.LocationFinder
import io.github.superrookiee.station.Screen
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.service.SeoulTrainService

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

    // 앱을 열 때마다 가까운 역을 출발역으로 잡는다. (설정에서 켜 두고 위치 접근을 허용한 경우에만)
    LifecycleResumeEffect(Unit) {
        model.detectDeparture(userInitiated = false)
        onPauseOrDispose {}
    }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        // 큰 제목 줄을 따로 두지 않고, 앱 아이콘과 이름을 막대 왼쪽에 적는다. 오른쪽에는 노선도와 설정.
        Row(
            Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(start = 20.dp, end = CardMetrics.margin),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, verticalAlignment = Alignment.CenterVertically) {
                AppMark()
                Spacer(Modifier.width(9.dp))
                Label("스테이션", TextSize.title2, p.displayWeight, maxLines = 1)
            }
            Row(Modifier.card(p.row, radius = 24.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                BarIcon(Icons.Map, "노선도") { model.stack.add(Screen.Map) }
                BarIcon(Icons.Settings, "설정") { model.stack.add(Screen.Settings) }
            }
        }
        Box(Modifier.weight(1f)) {
            if (searching || query.isNotEmpty()) {
                // 검색 칸에 글자를 넣으면 그 자리에서 도착역을 고른다.
                StationResults(query, model, exclude = model.departure) { station ->
                    closeSearch()
                    model.prepare(station)
                }
            } else {
                HomeList(model, onSearchDestination = { focus.requestFocus() })
            }
        }
        // 도착역 검색 칸은 손이 닿기 쉬운 화면 아래에 둔다. 자판이 올라오면 그 위로 따라 올라온다.
        SearchField(
            field, "도착역 검색",
            modifier = Modifier.padding(horizontal = 24.dp).padding(top = 8.dp, bottom = 10.dp),
            focusRequester = focus,
            onFocusChange = { if (it) searching = true },
            raised = true,
        )
    }

    model.preparing?.let { DepartSheet(model, it) }
}

// 도착역을 고른 뒤 올라오는 출발 준비 시트.
// 경유역과 간편 알림처럼 가끔만 쓰는 것을 홈에 늘 놓아 두지 않고, 떠나기 직전에 한 번만 묻는다.
// 소요 시간은 역 사이 운행 시간으로 셈하므로, 여기서 마음을 바꿔도 조회 횟수를 쓰지 않는다.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DepartSheet(model: AppModel, destination: String) {
    val p = LocalPalette.current
    val route = model.previewRoute(destination)
    ModalBottomSheet(onDismissRequest = { model.cancelPrepare() }, containerColor = p.canvas, contentColor = p.ink) {
        Column(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // 이 시트의 색 판: 어디서 어디로, 얼마나 걸리는지.
            Column(
                Modifier.fillMaxWidth().card(p.blockRoute, outlined = p.blocksFollowScheme).padding(20.dp).semantics(mergeDescendants = true) {},
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Eyebrow("${model.departure.orEmpty()} 출발", color = p.onBlock)
                Label("${destination}까지", TextSize.title, p.displayWeight, p.onBlock)
                Label(
                    if (route != null) {
                        val transfers = route.legs.size - 1
                        "약 ${maxOf(1, Math.round(route.seconds / 60).toInt())}분 · ${if (transfers == 0) "환승 없음" else "환승 ${transfers}회"}"
                    } else {
                        "이 경로는 찾지 못했습니다. 경유역을 바꾸거나 지워 보세요."
                    },
                    TextSize.subheadline, FontWeight.Medium, p.onBlock,
                )
            }

            val via = model.via
            Row(
                Modifier.fillMaxWidth().card().pressClickable(wash = p.ink, onClickLabel = "경유역 고르기") {
                    model.stack.add(Screen.Search(Screen.SearchPurpose.VIA))
                }.padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Via, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(10.dp))
                Label(if (via != null) "$via 경유" else "경유역 추가", TextSize.subheadline, FontWeight.Medium, modifier = Modifier.weight(1f))
                if (via != null) {
                    CircleIconButton(Icons.Close, "경유역 지우기", size = 34.dp) { model.via = null }
                } else {
                    Chevron()
                }
            }

            Column(Modifier.animateContentSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(Modifier.fillMaxWidth().card().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Label("간편 알림", TextSize.subheadline, FontWeight.Medium, modifier = Modifier.weight(1f))
                    AppSwitch(model.simpleNextTrip, { model.simpleNextTrip = it })
                }
                if (model.simpleNextTrip) {
                    FinePrint("열차를 조회하지 않습니다. 탑승 후 ‘지금 출발’을 누르면 역간 운행 시간으로 알립니다.", Modifier.padding(horizontal = 4.dp))
                }
            }

            PillButton("안내 시작", Modifier.fillMaxWidth().padding(top = 4.dp), primary = true, enabled = route != null) { model.startPrepared() }
        }
    }
}

// 위쪽 막대 오른쪽의 아이콘 단추
@Composable
private fun BarIcon(icon: ImageVector, description: String, onClick: () -> Unit) {
    Box(
        Modifier.size(46.dp).clip(CircleShape).clickable(role = Role.Button, onClickLabel = description, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = description, tint = LocalPalette.current.ink, modifier = Modifier.size(24.dp))
    }
}

@Composable
private fun HomeList(model: AppModel, onSearchDestination: () -> Unit) {
    val p = LocalPalette.current
    // 위치 권한을 아직 받지 않았으면 단추를 눌렀을 때 묻는다.
    val askLocation = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { granted ->
        if (granted.values.any { it }) model.detectDeparture(userInitiated = true) else model.locationDenied()
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = CardMetrics.margin, end = CardMetrics.margin, top = 8.dp, bottom = 24.dp),
    ) {
        // 경고는 놓치지 않게 맨 위에 둔다.
        if (model.quotaExceededToday) {
            item(key = "quota") {
                Row(
                    Modifier.padding(bottom = 22.dp).fillMaxWidth().card(p.blockAlert, outlined = p.blocksFollowScheme).padding(CardMetrics.padding),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Warning, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(22.dp))
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Label("오늘 실시간 조회 횟수를 모두 썼습니다", TextSize.subheadline, FontWeight.SemiBold, p.onBlock)
                        Spacer(Modifier.size(3.dp))
                        Label(
                            "하루 ${"%,d".format(SeoulTrainService.DAILY_QUOTA)}번까지만 받을 수 있어, 내일까지 실시간 조회가 어렵습니다. 간편 알림은 사용할 수 있어요.",
                            TextSize.footnote, color = p.onBlock,
                        )
                    }
                }
            }
        }

        // 어디서 어디로 갈지. 이 화면의 색 판이다.
        item(key = "route") {
            CardRows(color = p.blockRoute, rule = p.blockRule, ruleInset = CardMetrics.padding + 38.dp, outlined = p.blocksFollowScheme) {
                row {
                    PlaceRow(
                        Icons.Origin,
                        if (model.departure != null && model.departureIsAuto) "출발 · 가까운 역" else "출발",
                        model.departure, "출발역 선택",
                        trailing = {
                            if (model.isLocating) {
                                Box(Modifier.size(38.dp), contentAlignment = Alignment.Center) {
                                    CircularProgressIndicator(Modifier.size(20.dp), color = p.onBlock, strokeWidth = 2.dp)
                                }
                            } else {
                                CircleIconButton(Icons.NearMe, "현재 위치에서 가까운 역을 출발역으로", size = 38.dp, onBlock = true) {
                                    if (model.locationAuthorized) model.detectDeparture(userInitiated = true) else askLocation.launch(LocationFinder.permissions)
                                }
                            }
                        },
                    ) { model.stack.add(Screen.Search(Screen.SearchPurpose.DEPARTURE)) }
                }
                row { PlaceRow(Icons.Place, "도착", null, "도착역 검색", onClick = onSearchDestination) }
            }
            if (model.departure == null) GroupNote("처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다.")
        }

        item(key = "favorites") {
            Row(Modifier.fillMaxWidth().padding(start = CardMetrics.padding, top = 26.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                SectionTitle("즐겨찾기", Modifier.weight(1f).semantics { heading() })
                // 길게 누르는 방법을 몰라도 경로를 고칠 수 있게 눈에 보이는 단추를 둔다.
                if (model.favorites.isNotEmpty()) {
                    var menu by remember { mutableStateOf(false) }
                    Box {
                        HeaderPill("편집", Modifier.clip(CircleShape).clickable(role = Role.Button) { menu = true }, icon = Icons.Edit)
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            for (route in model.favorites) {
                                DropdownMenuItem(
                                    text = {
                                        Column {
                                            Label(route.title)
                                            route.detail?.let { Label(it, TextSize.caption) }
                                        }
                                    },
                                    onClick = { menu = false; model.stack.add(Screen.FavoriteEdit(route.id)) },
                                )
                            }
                        }
                    }
                }
            }
            // 출발·도착이나 최근 목록처럼 카드 안에 넣어, 어디까지가 즐겨찾기인지 보이게 한다.
            Row(
                Modifier
                    .fillMaxWidth()
                    .card(p.row)
                    .horizontalScroll(rememberScrollState())
                    .padding(16.dp),
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                verticalAlignment = Alignment.Top,
            ) {
                for (route in model.favorites) {
                    // 도착역의 노선 색으로 칠하고, 어디서 떠나는지는 아래에 작게 적는다.
                    val line = StationDirectory.lines(route.to).firstOrNull()
                    Shortcut(
                        title = route.to,
                        subtitle = "${route.from} 출발",
                        background = line?.let { rgb(it.hex) } ?: Color.Gray,
                        description = "${route.from}에서 ${route.to}${route.detail?.let { ", $it" } ?: ""}, 이 경로로 안내를 시작합니다",
                        onClick = { model.startFavorite(route) },
                        menu = listOf("편집" to { model.stack.add(Screen.FavoriteEdit(route.id)); Unit }, "즐겨찾기에서 빼기" to { model.deleteFavorite(route) }),
                    ) {
                        val tint = if (line?.darkTextOnBadge == true) Color.Black else Color.White
                        if (route.alarmSummary != null) {
                            Icon(Icons.Clock, contentDescription = null, tint = tint, modifier = Modifier.size(24.dp))
                        } else if (line != null && line.badge.length <= 2) {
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
                    description = "즐겨찾기에 경로 추가",
                    onClick = { model.stack.add(Screen.FavoriteEdit(null)) },
                ) {
                    Icon(Icons.Add, contentDescription = null, tint = p.ink, modifier = Modifier.size(24.dp))
                }
            }
            FinePrint(
                "누르면 그 경로로 바로 안내를 시작합니다. 길게 눌러도 고치거나 뺄 수 있습니다.",
                Modifier.padding(start = CardMetrics.padding, end = CardMetrics.padding, top = 8.dp),
            )
        }

        if (model.recents.isNotEmpty()) {
            item(key = "recents") {
                Row(
                    Modifier.fillMaxWidth().padding(start = CardMetrics.padding, top = 22.dp, bottom = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    SectionTitle("최근", Modifier.weight(1f).semantics { heading() })
                    HeaderPill("모두 지우기", Modifier.clip(CircleShape).clickable(role = Role.Button) { model.clearRecents() })
                }
                CardRows(ruleInset = CardMetrics.padding + 30.dp) {
                    for (station in model.recents) row { RecentRow(model, station) }
                }
                FinePrint(
                    "길게 누르면 지우거나 즐겨찾기에 넣을 수 있습니다.",
                    Modifier.padding(start = CardMetrics.padding, end = CardMetrics.padding, top = 8.dp),
                )
            }
        }

        val notice = when {
            model.keys.keyLooksWrong -> "개인 API 키에 쓸 수 없는 글자가 있습니다. 설정에서 확인해 주세요."
            model.keys.usesSampleKey -> "공개 샘플 키를 쓰고 있어 노선당 열차가 5대까지만 보입니다. 설정에서 개인 API 키를 넣으면 전체 열차가 보입니다."
            else -> null
        }
        if (notice != null) {
            item(key = "notice") {
                Row(
                    Modifier
                        .padding(top = 26.dp)
                        .fillMaxWidth()
                        .card(p.blockNotice, outlined = p.blocksFollowScheme)
                        .clickable(role = Role.Button, onClickLabel = "개인 API 키 입력 열기") { model.stack.add(Screen.ApiKey) }
                        .padding(horizontal = CardMetrics.padding, vertical = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Info, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(22.dp))
                    Spacer(Modifier.width(12.dp))
                    Label(notice, TextSize.footnote, color = p.onBlock, modifier = Modifier.weight(1f))
                    Spacer(Modifier.width(8.dp))
                    Icon(Icons.ChevronRight, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(18.dp))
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
    trailing: (@Composable () -> Unit)? = null,
    onClick: () -> Unit,
) {
    val p = LocalPalette.current
    val lines = value?.let(StationDirectory::lines) ?: emptyList()
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = CardMetrics.padding, vertical = 15.dp),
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
                lines.take(if (trailing != null) 2 else 3).forEach { LineBadge(it, compact = true) }
            }
        }
        if (trailing != null) {
            Spacer(Modifier.width(8.dp))
            trailing()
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
                    onClickLabel = "이 역까지 가는 길을 보여 줍니다",
                    onLongClickLabel = "더 보기",
                    onLongClick = { menu = true },
                    onClick = { model.prepare(station) },
                )
                .padding(horizontal = CardMetrics.padding, vertical = 15.dp),
            icon = Icons.Clock,
        )
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            // 즐겨찾기는 경로이므로, 지금 출발역에서 이 역까지 가는 길을 넣는다.
            model.departure?.let { departure ->
                DropdownMenuItem(
                    text = { Label(if (model.isFavorite(departure, station, null)) "즐겨찾기 해제" else "즐겨찾기") },
                    onClick = { menu = false; model.toggleFavorite(departure, station, null) },
                )
            }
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
