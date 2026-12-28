package io.github.superrookiee.station.ui

import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.togetherWith
import androidx.compose.ui.zIndex
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.layout.layout
import androidx.compose.runtime.Composable
import io.github.superrookiee.station.model.SubwayLine
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.draw.rotate
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.shape.RoundedCornerShape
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
fun HomeScreen(model: AppModel, onTicketStart: (Rect) -> Unit) {
    val p = LocalPalette.current
    val field = rememberTextFieldState()
    val query = field.text.toString()
    var searching by rememberSaveable { mutableStateOf(false) }
    val focus = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val active = searching || query.isNotEmpty()
    val pages = rememberSaveableStateHolder()

    fun closeSearch() {
        field.clearText()
        searching = false
        focusManager.clearFocus()
    }
    BackHandler(enabled = searching || query.isNotEmpty()) { closeSearch() }

    // 겹쳐 둔 승차권 가운데 꺼낸 경로. 꺼낸 동안에는 홈이 이 한 장과 그 상세만 보인다.
    var pulled by rememberSaveable { mutableStateOf<String?>(null) }
    val pulledRoute = model.favorites.firstOrNull { it.id == pulled }
    // 꺼낸 승차권이 화면에 놓인 자리. 안내 화면이 그 자리에서 펼쳐져 나오게 하는 데 쓴다.
    var pulledBounds by remember { mutableStateOf(Rect.Zero) }
    // 꺼낸 승차권을 다시 겹쳐 둔다. 상세에서 켠 간편 알림이 보이지 않는 채로 다음 안내에 남지 않게 지운다.
    fun closeTicket() {
        pulled = null
        model.simpleNextTrip = false
    }
    BackHandler(enabled = pulledRoute != null && !active) { closeTicket() }

    // 승차권에 적는 시각과, 어느 경로를 승차권으로 올릴지를 정하는 지금 시각. 홈을 켜 둔 채로 있어도 묵지 않게 한다.
    val now by produceState(ZonedDateTime.now()) {
        while (true) {
            delay(30_000)
            value = ZonedDateTime.now()
        }
    }
    // 겹쳐 두는 승차권의 순서(뒤에서 앞). 즐겨찾기에 둔 순서를 따르되, 지금 탈 만한 경로를 맨 앞에 두어 그 장만 다 보이게 한다.
    val featured = FavoriteRoute.featured(model.favorites, model.departure, now.dayOfWeek.value % 7 + 1, now.hour * 60 + now.minute)
    val tickets = if (featured != null) model.favorites.filter { it.id != featured.id } + featured else emptyList()
    // 정말 뺄지 묻고 있는 경로
    var removing by remember { mutableStateOf<FavoriteRoute?>(null) }

    // 앱을 열 때마다 가까운 역을 출발역으로 잡는다. (설정에서 켜 두고 위치 접근을 허용한 경우에만)
    LifecycleResumeEffect(Unit) {
        model.detectDeparture(userInitiated = false)
        onPauseOrDispose {}
    }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        // 위쪽 막대 대신 출발역을 적은 헤더를 둔다. 검색하는 동안에는 치워 결과를 넓게 보인다.
        // 노선도와 내 경로는 손이 닿기 쉬운 아래쪽 검색 칸 옆에, 설정은 헤더의 GPS 옆에 둔다.
        AnimatedVisibility(!active) {
            Crossfade(pulledRoute, animationSpec = tween(340), label = "home-header") { route ->
                if (route != null) {
                    // 승차권 관리는 한 메뉴에 모아 둔다.
                    Box(
                        Modifier.fillMaxWidth().padding(start = CardMetrics.margin, end = CardMetrics.margin, top = 6.dp, bottom = 10.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            CircleIconButton(Icons.Close, "닫기", size = 44.dp) { closeTicket() }
                            // 몇 번째 장인지 대신 어느 승차권인지를 이름으로 알린다.
                            Box(Modifier.weight(1f).heightIn(min = 44.dp), contentAlignment = Alignment.Center) {
                                Label(route.label, TextSize.body, FontWeight.SemiBold, maxLines = 1, modifier = Modifier.semantics { heading() })
                            }
                            Box {
                                var menu by remember(route.id) { mutableStateOf(false) }
                                CircleIconButton(Icons.More, "승차권 관리", size = 44.dp) { menu = true }
                                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                                    DropdownMenuItem(text = { Label("편집") }, onClick = {
                                        menu = false
                                        model.stack.add(Screen.FavoriteEdit(route.id))
                                    })
                                    DropdownMenuItem(text = { Label("즐겨찾기에서 빼기") }, onClick = {
                                        menu = false
                                        removing = route
                                    })
                                }
                            }
                        }
                    }
                } else {
                    HomeHeader(model)
                }
            }
        }
        if (!active && pulledRoute == null) {
            model.trip?.let { trip ->
                PillButton(
                    "안내로 돌아가기 · ${trip.destName}",
                    Modifier.fillMaxWidth().padding(horizontal = CardMetrics.margin),
                    primary = true, onClick = model::showTrip,
                )
            }
        }
        Crossfade(active, Modifier.weight(1f), animationSpec = tween(180), label = "station-search") { showResults ->
            if (showResults) {
                // 검색 칸에 글자를 넣으면 그 자리에서 도착역을 고른다.
                StationResults(query, model, exclude = model.departure) { station ->
                    closeSearch()
                    model.prepare(station)
                }
            } else {
                pages.SaveableStateProvider("home") {
                    HomeList(model, now, tickets, pulledRoute, { if (it == null) closeTicket() else pulled = it }, { pulledBounds = it })
                }
            }
        }
        // 도착역 검색 칸은 손이 닿기 쉬운 화면 아래에 둔다. 자판이 올라오면 그 위로 따라 올라온다.
        // 검색하는 동안에는 옆의 단추를 치워 검색 칸을 넓게 쓴다.
        if (pulledRoute != null) {
            // 승차권을 꺼낸 동안 검색 칸 자리에 두는 출발 버튼. 내용이 길어도 늘 손 닿는 아래쪽에 있다.
            val here = model.startsHere(pulledRoute)
            PillButton(
                if (here) "이 경로로 출발" else "${pulledRoute.from}에서 출발",
                Modifier.fillMaxWidth().padding(horizontal = CardMetrics.margin).padding(top = 8.dp, bottom = 10.dp),
                primary = true, enabled = model.previewRoute(pulledRoute) != null,
            ) {
                model.startFavorite(pulledRoute, autoPick = true)
                if (model.trip != null && !model.tripHidden || model.replacement != null) {
                    if (!model.tripHidden && !pulledBounds.isEmpty) onTicketStart(pulledBounds)
                    // 안내가 끝나 돌아왔을 때는 승차권이 다시 겹쳐져 있게 한다.
                    pulled = null
                }
            }
        } else {
            Row(
                Modifier.padding(horizontal = CardMetrics.margin).padding(top = 8.dp, bottom = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                SearchField(
                    field, "어디로 갈까요?",
                    modifier = Modifier.weight(1f),
                    focusRequester = focus,
                    onFocusChange = { if (it) searching = true },
                    raised = true,
                )
                AnimatedVisibility(!active, enter = expandHorizontally(tween(180)), exit = shrinkHorizontally(tween(180))) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CircleIconButton(Icons.Map, "노선도", size = 48.dp) { model.stack.add(Screen.Map) }
                        // 탑승 기록과 즐겨찾기 경로를 모아 둔 화면으로 간다.
                        CircleIconButton(Icons.Star, "내 경로", size = 48.dp) { model.stack.add(Screen.Pass) }
                    }
                }
            }
        }
    }

    model.preparing?.let { DepartSheet(model, it) }

    removing?.let { route ->
        AlertDialog(
            modifier = Modifier.dialogEdge(),
            onDismissRequest = { removing = null },
            title = { Label("즐겨찾기에서 뺄까요?", weight = FontWeight.SemiBold) },
            text = { Label("${route.title} 경로를 즐겨찾기에서 뺍니다.", TextSize.subheadline) },
            confirmButton = {
                TextButton(onClick = {
                    removing = null
                    // 꺼내 놓은 장이었으면 남은 장들을 다시 겹쳐 둔다.
                    if (pulled == route.id) closeTicket()
                    model.deleteFavorite(route)
                }) { Label("빼기", color = p.tint) }
            },
            dismissButton = { TextButton(onClick = { removing = null }) { Label("취소", color = p.tint) } },
        )
    }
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
                Modifier.fillMaxWidth().pressClickable(wash = p.ink, onClickLabel = "경유역 고르기") {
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
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Label("간편 알림", TextSize.subheadline, FontWeight.Medium, modifier = Modifier.weight(1f))
                    AppSwitch(model.simpleNextTrip, { model.simpleNextTrip = it })
                }
                if (model.simpleNextTrip) {
                    FinePrint("실시간 조회 없이 예상 시간에 알립니다. 탑승 후 ‘지금 출발’을 누르세요.", Modifier.padding(horizontal = 4.dp))
                }
            }

            PillButton("안내 시작", Modifier.fillMaxWidth().padding(top = 4.dp), primary = true, enabled = route != null) { model.startPrepared() }
        }
    }
}

@Composable
private fun HomeList(
    model: AppModel,
    now: ZonedDateTime,
    // 겹쳐 둘 승차권들 (뒤에서 앞). 즐겨찾기가 없으면 비어 있다.
    tickets: List<FavoriteRoute>,
    pulledRoute: FavoriteRoute?,
    onPull: (String?) -> Unit,
    onPulledBounds: (Rect) -> Unit,
) {
    val p = LocalPalette.current

    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = CardMetrics.margin, end = CardMetrics.margin, top = 8.dp, bottom = 24.dp),
    ) {
        // 경고는 놓치지 않게 맨 위에 둔다.
        if (model.quotaExceededToday) {
            item(key = "quota") {
                var expanded by remember { mutableStateOf(false) }
                Row(
                    Modifier.padding(bottom = 22.dp).fillMaxWidth().card(p.blockAlert, outlined = p.blocksFollowScheme)
                        .pressClickable(p.onBlock, onClickLabel = if (expanded) "접기" else "한도 설명 보기") { expanded = !expanded }
                        .padding(CardMetrics.padding),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Warning, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(22.dp))
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Label("오늘 조회 마감 · 간편 알림 가능 " + if (expanded) "⌃" else "⌄", TextSize.subheadline, FontWeight.SemiBold, p.onBlock)
                        AnimatedVisibility(expanded) {
                            Label("하루 ${SeoulTrainService.DAILY_QUOTA}회 한도에 도달했습니다. 내일부터 다시 조회할 수 있어요.", TextSize.footnote, color = p.onBlock)
                        }
                    }
                }
            }
        }

        if (tickets.isNotEmpty()) {
            // 즐겨찾기 경로를 승차권으로 겹쳐 둔다.
            // 줄로 늘어놓으면 출발과 도착이 작아져 한눈에 읽히지 않으므로, 장마다 큰 역 이름이 보이는 윗부분을 내민다.
            item(key = "tickets") {
                // 길게 눌러 메뉴를 띄운 장
                var held by remember { mutableStateOf<String?>(null) }
                TicketStack(tickets, pulledRoute?.id, onPull, Modifier.zIndex(1f).padding(top = 2.dp, bottom = 6.dp), held = held) { route, onClick, clickLabel ->
                    Ticket(
                        route, model.previewRoute(route), now,
                        modifier = Modifier.onGloballyPositioned { if (route.id == pulledRoute?.id) onPulledBounds(it.boundsInRoot()) },
                        here = model.startsHere(route),
                        summaryOnly = pulledRoute == null && route.id != tickets.last().id && held != route.id,
                        onClick = onClick,
                        onClickLabel = clickLabel,
                        expanded = pulledRoute != null,
                        onEdit = { model.stack.add(Screen.FavoriteEdit(route.id)) },
                        onDelete = { model.deleteFavorite(route) },
                        menu = held == route.id,
                        onHeld = { on -> if (on) held = route.id else if (held == route.id) held = null },
                    )
                }
                AnimatedContent(
                    targetState = pulledRoute,
                    contentKey = { it?.id },
                    transitionSpec = {
                        if (initialState != null && targetState != null) {
                            // 옆으로 넘어가는 것은 승차권뿐이므로 아래 항목은 제자리에서 바꾼다.
                            (fadeIn(tween(240, 40)) togetherWith fadeOut(tween(180))).using(null)
                        } else {
                            val enter = if (targetState != null) {
                                fadeIn(tween(320, 160)) + slideInVertically(tween(320, 160)) { it / 28 }
                            } else fadeIn(tween(400, 240))
                            (enter togetherWith fadeOut(tween(if (targetState != null) 160 else 240))).using(null)
                        }
                    },
                    label = "ticket-detail",
                ) { route ->
                    if (route != null) {
                        // 꺼낸 승차권 아래에 떠나기 전에 정할 것을 모아 보인다.
                        TicketDetail(model, route, Modifier.padding(top = 8.dp))
                    } else {
                        Column {
                            Row(
                                Modifier.fillMaxWidth().padding(start = CardMetrics.padding, top = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Spacer(Modifier.weight(1f))
                                CircleIconButton(Icons.Add, "즐겨찾기에 경로 추가", size = 44.dp) { model.stack.add(Screen.FavoriteEdit(null)) }
                            }
                        }
                    }
                }
            }
        } else {
            // 즐겨찾기가 아직 없으면 승차권 자리에 경로를 넣는 길을 둔다.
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

        // 승차권을 꺼낸 동안에는 그 한 장에만 눈이 가게 나머지를 치운다.
        if (model.recents.isNotEmpty() && pulledRoute == null) {
            item(key = "recents") {
                Row(
                    Modifier.fillMaxWidth().padding(start = CardMetrics.padding, top = 22.dp, bottom = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Eyebrow("최근 목적지", Modifier.weight(1f).semantics { heading() })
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
            model.keys.usesSampleKey -> "샘플 키로는 노선당 5대만 표시됩니다. 개인 키 설정하기"
            else -> null
        }
        if (notice != null && pulledRoute == null) {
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

// 홈 맨 위의 헤더: "강남에서". 어디서 떠나는지를 큰 글씨로 적고, 누르면 도착역을 골라 바로 떠난다.
// 출발역은 도착역을 고르는 화면에서 바꾼다. 출발역이 아직 없으면 출발역부터 고른다.
// 아래 검색 칸의 "어디로 갈까요?"와 이어 읽혀서, 출발과 도착을 따로 묻는 카드가 없어도 된다.
@Composable
private fun HomeHeader(model: AppModel) {
    val p = LocalPalette.current
    val departure = model.departure
    var previous by remember { mutableStateOf(departure) }
    var changed by remember { mutableStateOf(false) }
    LaunchedEffect(departure) {
        changed = previous != null && previous != departure && model.departureIsAuto
        previous = departure
        if (changed) {
            delay(3000)
            changed = false
        }
    }
    // 위치 권한을 아직 받지 않았으면 단추를 눌렀을 때 묻는다.
    val askLocation = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { granted ->
        if (granted.values.any { it }) model.detectDeparture(userInitiated = true) else model.locationDenied()
    }
    Row(
        Modifier.fillMaxWidth().padding(start = CardMetrics.margin + CardMetrics.padding, end = CardMetrics.margin, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.Bottom,
    ) {
        Column(
            Modifier
                .weight(1f)
                .clip(RoundedCornerShape(p.radiusSmall))
                .clickable(role = Role.Button, onClickLabel = if (departure == null) "출발역을 고릅니다" else "도착역을 골라 바로 안내를 시작합니다") {
                    model.stack.add(Screen.Search(if (departure == null) Screen.SearchPurpose.DEPARTURE else Screen.SearchPurpose.DESTINATION))
                }
                .clearAndSetSemantics {
                    contentDescription = departure?.let { "출발역 $it" + if (model.departureIsAuto) ", 가까운 역" else "" } ?: "출발역을 정해 주세요"
                    heading()
                },
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Eyebrow(if (changed) "가까운 역으로 변경했어요" else if (departure != null && model.departureIsAuto) "가까운 역" else "출발역")
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                // 역 이름만 굵게 해서 굵기로 눈에 띄게 한다.
                val title = if (departure != null) {
                    AnnotatedString("${departure}에서", listOf(AnnotatedString.Range(SpanStyle(fontWeight = FontWeight.Bold), 0, departure.length)))
                } else {
                    AnnotatedString("어디서 떠나나요?")
                }
                Crossfade(title, Modifier.weight(1f, fill = false), animationSpec = tween(220), label = "departure") {
                    BasicText(it, style = textStyle(TextSize.title, p.detailWeight, p.ink), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Icon(Icons.ChevronRight, contentDescription = null, tint = p.ink, modifier = Modifier.size(18.dp).rotate(if (departure == null) 90f else 0f))
                departure?.let(StationDirectory::lines)?.take(3)?.forEach { LineBadge(it, compact = true) }
            }
        }
        Spacer(Modifier.width(8.dp))
        if (model.isLocating) {
            Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(Modifier.size(20.dp), color = p.ink, strokeWidth = 2.dp)
            }
        } else {
            CircleIconButton(Icons.MyLocation, "현재 위치에서 가까운 역을 출발역으로", size = 44.dp) {
                if (model.locationAuthorized) model.detectDeparture(userInitiated = true) else askLocation.launch(LocationFinder.permissions)
            }
        }
        Spacer(Modifier.width(8.dp))
        CircleIconButton(Icons.Settings, "설정", size = 44.dp) { model.stack.add(Screen.Settings) }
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

// 홈 헤더에 적힌 지금 출발역에서 떠나는 경로인지
private fun AppModel.startsHere(route: FavoriteRoute): Boolean =
    departure?.let { SubwayLine.transferKey(it) == SubwayLine.transferKey(route.from) } ?: false
