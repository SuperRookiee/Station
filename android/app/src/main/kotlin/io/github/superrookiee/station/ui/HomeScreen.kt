package io.github.superrookiee.station.ui

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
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
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.service.SeoulTrainService
import java.time.ZonedDateTime
import kotlinx.coroutines.delay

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
    // 승차권에 적는 시각과, 어느 경로를 승차권으로 올릴지를 정하는 지금 시각. 홈을 켜 둔 채로 있어도 묵지 않게 한다.
    val now by produceState(ZonedDateTime.now()) {
        while (true) {
            delay(30_000)
            value = ZonedDateTime.now()
        }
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

        val featured = FavoriteRoute.featured(model.favorites, model.departure, now.dayOfWeek.value % 7 + 1, now.hour * 60 + now.minute)
        if (featured != null) {
            // 즐겨찾기 경로를 승차권 한 장씩으로 놓고 옆으로 넘긴다. 지금 탈 만한 경로가 맨 앞이다.
            // 줄로 늘어놓으면 출발과 도착이 작아져 한눈에 읽히지 않으므로, 한 번에 한 장만 크게 보인다.
            item(key = "tickets") {
                val tickets = listOf(featured) + model.favorites.filter { it.id != featured.id }
                val pager = rememberPagerState { tickets.size }
                // 장이 넘어간 것을 손끝으로도 알 수 있게 한다. 자주 넘기는 것이라 가장 약한 진동을 쓴다.
                val haptics = LocalHapticFeedback.current
                var settled by remember { mutableIntStateOf(pager.currentPage) }
                LaunchedEffect(pager.currentPage) {
                    if (pager.currentPage != settled) {
                        settled = pager.currentPage
                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    }
                }
                HorizontalPager(
                    pager,
                    // 목록의 양옆 여백 밖으로 내밀어, 승차권이 화면 끝에서 끝까지 넘어가게 한다.
                    Modifier.layout { measurable, constraints ->
                        val extra = CardMetrics.margin.roundToPx()
                        val placeable = measurable.measure(constraints.copy(minWidth = constraints.maxWidth + extra * 2, maxWidth = constraints.maxWidth + extra * 2))
                        layout(constraints.maxWidth, placeable.height) { placeable.place(-extra, 0) }
                    },
                    // 다음 장이 있으면 그 끝이 살짝 보이게 해서 넘길 수 있다는 것을 알린다.
                    contentPadding = PaddingValues(start = CardMetrics.margin, end = if (tickets.size > 1) CardMetrics.margin + 22.dp else CardMetrics.margin, top = 2.dp, bottom = 6.dp),
                    pageSpacing = 10.dp,
                    verticalAlignment = Alignment.Top,
                    key = { tickets[it].id },
                ) { page ->
                    val route = tickets[page]
                    Ticket(
                        route, model.previewRoute(route), now,
                        onStart = { model.startFavorite(route, autoPick = true) },
                        onEdit = { model.stack.add(Screen.FavoriteEdit(route.id)) },
                        onDelete = { model.deleteFavorite(route) },
                    )
                }
                Row(
                    Modifier.fillMaxWidth().padding(start = CardMetrics.padding, top = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (tickets.size > 1) {
                        Row(
                            Modifier.clearAndSetSemantics {
                                contentDescription = "즐겨찾기 ${tickets.size}개 가운데 ${pager.currentPage + 1}번째. 옆으로 밀면 다른 경로가 나옵니다"
                            },
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            repeat(tickets.size) { i ->
                                val on = i == pager.currentPage
                                val width by animateDpAsState(if (on) 18.dp else 6.dp, label = "ticket-dot")
                                Box(Modifier.size(width, 6.dp).clip(CircleShape).background(p.ink.copy(alpha = if (on) 1f else 0.3f)))
                            }
                        }
                    }
                    Spacer(Modifier.weight(1f))
                    HeaderPill(
                        "경로 추가",
                        Modifier.clip(CircleShape).clickable(role = Role.Button, onClickLabel = "즐겨찾기에 경로 추가") { model.stack.add(Screen.FavoriteEdit(null)) },
                        icon = Icons.Add,
                    )
                }
                if (tickets.size > 1) {
                    FinePrint(
                        "옆으로 밀면 다른 경로가 나옵니다. 길게 누르면 고치거나 뺄 수 있습니다.",
                        Modifier.padding(start = CardMetrics.padding, end = CardMetrics.padding, top = 10.dp),
                    )
                }
            }
        } else {
            // 즐겨찾기가 아직 없으면 어디서 어디로 갈지가 색 판이다.
            item(key = "route") {
                PlaceRows(model, onBlock = true, onSearchDestination)
                if (model.departure == null) GroupNote("처음이라면 출발역부터 정해 주세요. 한 번 정하면 기억해 둡니다.")
            }
            item(key = "favorites") {
                SectionTitle("즐겨찾기", Modifier.padding(start = CardMetrics.padding, top = 26.dp, bottom = 10.dp).semantics { heading() })
                CardRows {
                    row {
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clickable(role = Role.Button, onClickLabel = "즐겨찾기에 경로 추가") { model.stack.add(Screen.FavoriteEdit(null)) }
                                .padding(horizontal = CardMetrics.padding, vertical = 15.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(Icons.Add, contentDescription = null, tint = p.ink, modifier = Modifier.size(22.dp))
                            Spacer(Modifier.width(12.dp))
                            Label("경로 추가", TextSize.body, FontWeight.Medium)
                        }
                    }
                }
                FinePrint(
                    "늘 타는 경로를 넣어 두면 출발역과 도착역이 적힌 승차권으로 맨 위에 올라옵니다.",
                    Modifier.padding(start = CardMetrics.padding, end = CardMetrics.padding, top = 8.dp),
                )
            }
        }

        if (featured != null) {
            // 즐겨찾기에 없는 곳으로 갈 때. 색 판은 승차권 하나뿐이므로 여기는 보통 카드로 둔다.
            item(key = "route") {
                SectionTitle("다른 곳으로", Modifier.padding(start = CardMetrics.padding, top = 26.dp, bottom = 10.dp).semantics { heading() })
                PlaceRows(model, onBlock = false, onSearchDestination)
            }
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

// 출발역과 도착역을 정하는 두 줄. 색 판 위에 놓일 때와 보통 카드에 놓일 때 글씨 색만 다르다.
@Composable
private fun PlaceRows(model: AppModel, onBlock: Boolean, onSearchDestination: () -> Unit) {
    val p = LocalPalette.current
    val ink = if (onBlock) p.onBlock else p.ink
    // 위치 권한을 아직 받지 않았으면 단추를 눌렀을 때 묻는다.
    val askLocation = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { granted ->
        if (granted.values.any { it }) model.detectDeparture(userInitiated = true) else model.locationDenied()
    }
    CardRows(
        color = if (onBlock) p.blockRoute else p.row,
        rule = if (onBlock) p.blockRule else p.hairline,
        ruleInset = CardMetrics.padding + 38.dp,
        outlined = !onBlock || p.blocksFollowScheme,
    ) {
        row {
            PlaceRow(
                Icons.Origin,
                if (model.departure != null && model.departureIsAuto) "출발 · 가까운 역" else "출발",
                model.departure, "출발역 선택", ink,
                trailing = {
                    if (model.isLocating) {
                        Box(Modifier.size(38.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(Modifier.size(20.dp), color = ink, strokeWidth = 2.dp)
                        }
                    } else {
                        CircleIconButton(Icons.NearMe, "현재 위치에서 가까운 역을 출발역으로", size = 38.dp, onBlock = onBlock) {
                            if (model.locationAuthorized) model.detectDeparture(userInitiated = true) else askLocation.launch(LocationFinder.permissions)
                        }
                    }
                },
            ) { model.stack.add(Screen.Search(Screen.SearchPurpose.DEPARTURE)) }
        }
        row { PlaceRow(Icons.Place, "도착", null, "도착역 검색", ink, onClick = onSearchDestination) }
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
    ink: Color,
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
            Icon(icon, contentDescription = null, tint = ink, modifier = Modifier.size(24.dp))
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f).clearAndSetSemantics {}) {
                Eyebrow(title, color = ink)
                Spacer(Modifier.size(3.dp))
                Label(value ?: placeholder, TextSize.title3, if (value == null) p.detailWeight else FontWeight.SemiBold, ink, maxLines = 1)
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
