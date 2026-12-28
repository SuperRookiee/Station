package io.github.superrookiee.station.ui

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.animation.core.Animatable
import androidx.compose.ui.draw.rotate
import android.Manifest
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.text.format.DateFormat
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import io.github.superrookiee.station.model.Candidate
import io.github.superrookiee.station.model.FastTransfer
import io.github.superrookiee.station.model.Leg
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.service.SeoulTrainService
import io.github.superrookiee.station.trip.InAppBanner
import io.github.superrookiee.station.trip.TripHost
import io.github.superrookiee.station.trip.TripState
import io.github.superrookiee.station.trip.TripTracker
import io.github.superrookiee.station.trip.TripTracker.Phase
import java.text.SimpleDateFormat
import java.time.Duration
import java.time.Instant
import java.util.Date
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

// 접어 두었을 때 보이는 열차 수
private const val SHOWN_TRAINS = 2

// 큰 제목의 글씨 크기
private val TITLE = 28.sp
private val LARGE_TITLE = 34.sp

// 안내 중에 바꿀 수 있는 것
private enum class RouteChange { DEPARTURE, VIA }

// 고른 열차를 따라가며 어디서 타고 내릴지 알려 주는 화면.
//
// `stationPicker`는 안내 중에 출발역·경유역을 바꿀 때 띄우는 역 검색 화면이다. 화면 전체를 덮어 그린다.
// 넘기지 않으면 이름으로만 찾는 간단한 것을 쓴다.
// 화면의 단계. 한 화면에 모든 것을 늘어놓지 않고, 단계마다 그때 필요한 것만 놓는다.
// 화면은 그대로 두고 카드만 나타나고 사라지며 바뀌므로 다른 화면으로 넘어간 느낌이 들지 않는다.
internal enum class TripStage {
    // 탈 열차를 고르는 중: 경로 기준, 노선 그림, 오는 열차 목록
    PICKING,

    // 열차를 골랐거나 타고 있다: 도착 예상, 고른 열차, 노선 그림
    ON_TRAIN,

    // 간편 알림: 열차를 조회하지 않으므로 남은 시간과 출발 단추만
    SIMPLE,
    ARRIVED,
}

internal fun tripStage(phase: Phase, simple: Boolean, hasTrain: Boolean): TripStage = when {
    phase == Phase.Arrived -> TripStage.ARRIVED
    simple -> TripStage.SIMPLE
    hasTrain -> TripStage.ON_TRAIN
    else -> TripStage.PICKING
}

private fun stageOf(state: TripState): TripStage =
    tripStage(state.phase, state.simple, hasTrain = state.trainNo != null && state.train != null)

// 카드 사이의 간격. 사라진 카드가 빈 간격을 남기지 않도록, 줄 간격으로 띄우지 않고 카드마다 아래에 붙인다.
private val GAP = 20.dp

// 단계에 따라 나타나고 사라지는 카드 한 장. 살짝 아래에서 떠오르며 자리를 벌리고, 사라질 때는 흐려지며 자리를 좁힌다.
// 기기에서 애니메이션을 껐으면 시스템이 길이를 0으로 만들어 곧바로 바뀐다.
@Composable
private fun ColumnScope.StageCard(visible: Boolean, content: @Composable () -> Unit) {
    val soft = spring<Float>(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow)
    AnimatedVisibility(
        visible,
        enter = fadeIn(soft) + expandVertically(spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow), expandFrom = Alignment.Top) +
            slideInVertically(spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow)) { it / 8 },
        exit = fadeOut(tween(180)) + shrinkVertically(tween(260), shrinkTowards = Alignment.Top),
    ) {
        Box(Modifier.padding(bottom = GAP)) { content() }
    }
}

@Composable
fun TripScreen(
    tracker: TripTracker,
    host: TripHost,
    ticketSource: Rect? = null,
    stationPicker: @Composable (title: String, prompt: String, exclude: String?, onBack: () -> Unit, onSelect: (String) -> Unit) -> Unit =
        { title, prompt, exclude, onBack, onSelect -> TripStationPicker(title, prompt, exclude, onBack, onSelect) },
) {
    val p = LocalPalette.current
    val state = observe(tracker)
    val arrived = state.phase == Phase.Arrived
    val current by rememberUpdatedState(tracker)
    var changing by remember { mutableStateOf<RouteChange?>(null) }
    var confirmingEnd by remember { mutableStateOf(false) }
    // 승차역으로 오는 열차를 전부 펼쳐 보는지. 평소에는 먼저 올 것만 보인다.
    var showsAllTrains by remember { mutableStateOf(false) }
    LaunchedEffect(tracker, state.legIndex) { showsAllTrains = false }
    // 덜 쓰는 기능을 모아 둔 시트를 올렸는지
    var showsMore by remember { mutableStateOf(false) }
    val scroll = rememberScrollState()

    TripEffects(tracker, state, host)

    // 안내 중에 뒤로 가기를 누르면 바로 끝내지 않고 먼저 묻는다.
    BackHandler {
        if (changing != null) changing = null else if (arrived) host.endTrip() else confirmingEnd = true
    }

    val picking = changing
    if (picking != null) {
        stationPicker(
            if (picking == RouteChange.DEPARTURE) "출발역 변경" else "경유역",
            "역 이름 또는 초성",
            state.destName,
            { changing = null },
        ) { station ->
            changing = null
            if (picking == RouteChange.DEPARTURE) host.changeDeparture(station) else host.via = station
            host.startTrip(state.destName)
        }
        return
    }

    Box(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        Column(Modifier.fillMaxSize()) {
            TripBar(
                title = "${state.originName} → ${state.destName}",
                arrived = arrived,
                hasVia = state.via != null,
                onChange = { changing = it },
                onClearVia = {
                    host.via = null
                    host.startTrip(state.destName)
                },
                onEnd = { if (arrived) host.endTrip() else confirmingEnd = true },
            )
            // 경로를 바꾸면 안내가 새것으로 바뀐다. 경로를 고르는 단추는 제자리에 두고,
            // 그 위아래의 내용만 옛것이 흐려지며 새것으로 바뀌게 한다.
            Column(
                // 맨 아래에는 ‘더 보기’ 단추가 떠 있으므로 그만큼 비워 둔다.
                Modifier.fillMaxSize().verticalScroll(scroll).padding(top = 8.dp, bottom = 64.dp),
            ) {
                Crossfade(tracker, animationSpec = tween(300), label = "trip-top") { shown ->
                    val s = observe(shown)
                    val done = s.phase == Phase.Arrived
                    Column(Modifier.padding(bottom = GAP), verticalArrangement = Arrangement.spacedBy(GAP)) {
                        if (s.quotaExceeded && !done) QuotaBanner(s)
                        if (host.notificationsDenied && !done) NotificationBanner()
                        // 홈에서 누른 승차권이 그대로 이어지는 것처럼, 안내 내내 같은 승차권이 맨 위에 놓인다.
                        TripTicket(s, s.approachMessage(host.alightStopsBefore), ticketSource)
                        if (!s.recovering && !s.simple && !s.sleeping) Sign(s)
                    }
                }
                if (arrived) {
                    ArrivedActions(host, state)
                } else {
                    // 경로 기준은 열차를 고르기 전에만 묻는다. 고른 뒤에는 ‘다시 고르기’로 돌아와 바꾼다.
                    StageCard(host.routeOptions.size > 1 && state.legIndex == 0 && !state.boarded && stageOf(state) == TripStage.PICKING) {
                        RouteChooser(host)
                    }
                    Crossfade(tracker, animationSpec = tween(300), label = "trip-body") { shown ->
                        val s = observe(shown)
                        // 사라지는 중인 옛 안내를 눌러도 아무 일도 일어나지 않게 한다. (끝낸 안내가 다시 돌면 안 된다)
                        fun live(action: () -> Unit) {
                            if (shown === current) action()
                        }
                        if (s.phase != Phase.Arrived) {
                            val stage = stageOf(s)
                            Column {
                                // 남은 시간과 간편 알림의 단추. 보일 것이 없을 때는 빈 자리도 두지 않는다.
                                StageCard(s.simple || s.sleeping) { TripTools(s, shown, ::live) }
                                if (s.recovering) {
                                    Pill("${s.leg.destName}역에 도착했어요", PillKind.SECONDARY, compact = true,
                                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = GAP), onClick = { live { shown.confirmArrival() } })
                                }
                                if (!s.simple && (!s.sleeping || s.phase == Phase.Lost)) {
                                    Box(Modifier.padding(bottom = GAP)) {
                                        TrackCard(s, s.approachMessage(host.alightStopsBefore) != null, onPreview = { live { shown.preview(it) } }, onSelect = { live { shown.selectTrain(it) } })
                                    }
                                    Box(Modifier.padding(bottom = GAP)) {
                                        TrainSection(
                                            s, stage == TripStage.ON_TRAIN, host.usesSampleKey, showsAllTrains,
                                            onToggleAll = { showsAllTrains = !showsAllTrains },
                                            onSelect = { live { shown.selectTrain(it) } },
                                            onReselect = { live { shown.clearTrain() } },
                                        )
                                    }
                                }
                                if (!s.simple) Warnings(s)
                            }
                        }
                    }
                }
            }
        }
        // 덜 쓰는 기능은 화면에 늘어놓지 않고, 아래의 단추로 올리는 시트에 모아 둔다.
        AnimatedVisibility(!arrived, Modifier.align(Alignment.BottomCenter), enter = fadeIn(), exit = fadeOut()) {
            // 단추가 카드의 글씨 위에 겹쳐 떠 있지 않게, 바탕을 깐 띠 위에 놓는다.
            Box(Modifier.fillMaxWidth().background(p.canvas).padding(top = 10.dp, bottom = 12.dp), contentAlignment = Alignment.Center) {
                Pill("더 보기", PillKind.SECONDARY, compact = true, icon = TripIcons.More) { showsMore = true }
            }
        }
        BannerOverlay(host, Modifier.align(Alignment.TopCenter))
    }

    if (showsMore && !arrived) {
        TripMoreSheet(
            state, host,
            onDismiss = { showsMore = false },
            onNextTrain = { id -> if (tracker.state.value.nextTrain(Instant.now())?.id == id) tracker.selectTrain(id) },
            onSleep = { tracker.setSleeping(!state.sleeping, Instant.now()) },
            onRefresh = { if (state.canRefreshManually()) tracker.start() },
        )
    }

    if (confirmingEnd) {
        AlertDialog(
            modifier = Modifier.dialogEdge(),
            onDismissRequest = { confirmingEnd = false },
            title = { Label("안내를 끝낼까요?", weight = FontWeight.SemiBold) },
            text = { Label("끝내면 하차 알림이 더 이상 울리지 않습니다.", TextSize.subheadline) },
            confirmButton = {
                TextButton(onClick = {
                    confirmingEnd = false
                    host.endTrip()
                }) { Label("안내 종료", weight = FontWeight.SemiBold, color = warningRed()) }
            },
            dismissButton = { TextButton(onClick = { confirmingEnd = false }) { Label("계속 안내받기", color = p.tint) } },
        )
    }
}

// 안내의 지금 상태를 화면이 지켜보게 한다. 화면이 보이는 동안에만 받는다.
@Composable
private fun observe(tracker: TripTracker): TripState {
    val owner = LocalLifecycleOwner.current
    val holder = remember(tracker) { mutableStateOf(tracker.state.value) }
    LaunchedEffect(tracker, owner) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            tracker.state.collect { holder.value = it }
        }
    }
    return holder.value
}

// 화면에 그리는 것 말고 이 화면이 하는 일들.
@Composable
private fun TripEffects(tracker: TripTracker, state: TripState, host: TripHost) {
    // 안내를 시작할 때 알림을 보내도 되는지 묻는다. 이미 물었으면 켜져 있는지만 확인한다.
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { host.notificationsAsked() }
    LaunchedEffect(Unit) {
        if (host.shouldAskNotifications) ask.launch(Manifest.permission.POST_NOTIFICATIONS) else host.refreshNotificationStatus()
    }

    // 앱을 내려 둔 동안에는 위치 확인이 멈출 수 있으므로, 돌아오면 바로 다시 확인한다.
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, tracker) {
        var left = false
        var paused = false
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_STOP -> left = true
                Lifecycle.Event.ON_PAUSE -> paused = true
                Lifecycle.Event.ON_START -> if (left) {
                    left = false
                    if (tracker.phase != Phase.Arrived) tracker.start()
                }
                Lifecycle.Event.ON_RESUME -> if (paused) {
                    paused = false
                    host.refreshNotificationStatus()
                }
                else -> {}
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }

    // 안내 화면이 떠 있는 동안 화면이 꺼지지 않게 한다.
    val view = LocalView.current
    val keepAwake = host.keepAwake
    DisposableEffect(view, keepAwake) {
        view.keepScreenOn = keepAwake
        onDispose { view.keepScreenOn = false }
    }

    // 상태가 바뀌면 손끝으로도 알린다.
    val haptics = LocalHapticFeedback.current
    val last = remember(tracker) { arrayOf(state.phase) }
    LaunchedEffect(tracker, state.phase) {
        val phase = state.phase
        if (phase == last[0]) return@LaunchedEffect
        last[0] = phase
        when {
            phase == Phase.Arrived -> haptics.performHapticFeedback(HapticFeedbackType.Confirm)
            phase is Phase.Riding && phase.stops == 0 -> haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            phase == Phase.Lost -> haptics.performHapticFeedback(HapticFeedbackType.Reject)
            phase is Phase.Riding -> haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
            else -> {}
        }
    }
}

// MARK: - 화면 위쪽의 막대

@Composable
private fun TripBar(title: String, arrived: Boolean, hasVia: Boolean, onChange: (RouteChange) -> Unit, onClearVia: () -> Unit, onEnd: () -> Unit) {
    val p = LocalPalette.current
    Box(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
        Label(title, TextSize.body, FontWeight.SemiBold, maxLines = 1, modifier = Modifier.padding(horizontal = 100.dp).semantics { heading() })
        if (!arrived) {
            Box(Modifier.align(Alignment.CenterStart)) {
                var open by remember { mutableStateOf(false) }
                BarButton("경로변경") { open = true }
                DropdownMenu(open, onDismissRequest = { open = false }) {
                    DropdownMenuItem(
                        text = { Label("출발역 변경") },
                        leadingIcon = { Icon(Icons.ArrowOut, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp)) },
                        onClick = {
                            open = false
                            onChange(RouteChange.DEPARTURE)
                        },
                    )
                    DropdownMenuItem(
                        text = { Label(if (hasVia) "경유역 변경" else "경유역 추가") },
                        leadingIcon = { Icon(Icons.Via, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp)) },
                        onClick = {
                            open = false
                            onChange(RouteChange.VIA)
                        },
                    )
                    if (hasVia) {
                        DropdownMenuItem(
                            text = { Label("경유역 지우기", color = warningRed()) },
                            leadingIcon = { Icon(Icons.Close, contentDescription = null, tint = warningRed(), modifier = Modifier.size(20.dp)) },
                            onClick = {
                                open = false
                                onClearVia()
                            },
                        )
                    }
                }
            }
        }
        Box(Modifier.align(Alignment.CenterEnd)) { BarButton(if (arrived) "닫기" else "안내종료", onClick = onEnd) }
    }
}

// MARK: - 맨 위: 제목과 역 이름판

// 이 안내의 승차권. 이 화면의 색 판이다.
// 위쪽에는 어디서 어디로 가는지와 남은 시간·도착 예상 시각을, 점선 아래에는 지금 할 일을 적는다.
// 단계가 바뀌면 판을 갈아 끼우지 않고 색과 글만 바꿔서, 같은 승차권을 계속 들고 있는 것처럼 보이게 한다.
@Composable
private fun TripTicket(state: TripState, approach: String?, source: Rect?) {
    // 처음 눌렀던 승차권에서만 이어진다. 갱신으로 카드 높이가 바뀌어도 다시 이동하지 않는다.
    var target by remember { mutableStateOf<Rect?>(null) }
    val progress = remember { Animatable(if (source == null) 1f else 0f) }
    LaunchedEffect(target) {
        if (target != null) progress.animateTo(1f, tween(340))
    }
    val entrance = if (source == null) Modifier else Modifier.onGloballyPositioned {
        if (target == null) target = it.boundsInRoot()
    }.graphicsLayer {
        val end = target ?: return@graphicsLayer
        val remaining = 1f - progress.value
        translationX = (source.center.x - end.center.x) * remaining
        translationY = (source.center.y - end.center.y) * remaining
        scaleX = 1f + (source.width / size.width.coerceAtLeast(1f) - 1f) * remaining
        scaleY = scaleX
    }
    val p = LocalPalette.current
    val context = LocalContext.current
    val phase = state.phase
    val arrived = phase == Phase.Arrived
    val onTrain = stageOf(state) == TripStage.ON_TRAIN
    val transfers = state.legs.size - 1
    val color by animateColorAsState(if (arrived) p.blockDone else if (approach != null) p.blockAlert else if (onTrain) p.blockArrival else p.blockRoute, tween(300), label = "ticket-color")
    val riding = phase is Phase.Riding && phase.stops > 0 && !state.recovering && !state.simple
    val spoken = approach ?: if (riding) "${state.currentStationLabel}은 ${state.currentStationName}입니다" else state.headline
    TicketCard(
        Modifier.padding(horizontal = 16.dp).then(entrance).semantics(mergeDescendants = true) {},
        color = color,
        top = {
            Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    // 같은 노선을 두 번 타도 배지는 하나만 둔다.
                    state.legs.map { it.line }.distinctBy { it.name }.forEach { LineBadge(it, compact = true) }
                    Spacer(Modifier.weight(1f))
                    AnimatedVisibility(arrived, enter = scaleIn(tween(320), initialScale = 1.4f) + fadeIn()) {
                        Row(
                            Modifier.rotate(-5f).border(1.5.dp, p.onBlock, CircleShape).padding(horizontal = 9.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(TripIcons.Check, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(14.dp))
                            Eyebrow("안내 완료", color = p.onBlock)
                        }
                    }
                    if (!arrived) {
                        state.via?.let { Eyebrow("$it 경유", color = p.onBlock) }
                    }
                }
                // 남은 시간은 구간마다 운행 시간을 더해 셈하므로 한 번만 구해 나눠 쓴다.
                val left = state.secondsToFinal
                TicketEndpoints(
                    state.originName, state.destName,
                    fromNote = if (arrived) null else if (state.boarded) "이동 중" else "승차 전",
                    toNote = if (arrived) null else clock(context, left),
                    above = if (arrived) null else "약 ${minutes(left)}분",
                    below = if (arrived) null else if (transfers == 0) "환승 없음" else "환승 ${transfers}회",
                )
            }
        },
        stub = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                // 지금 역 이름만 굵게 해서 굵기로 눈에 띄게 한다.
                val title = if (approach != null) AnnotatedString(keepWords(approach)) else if (riding) {
                    val lead = keepWords("${state.currentStationLabel}은 ")
                    val name = keepWords(state.currentStationName)
                    AnnotatedString(
                        lead + keepWords("${state.currentStationName}입니다"),
                        listOf(AnnotatedString.Range(SpanStyle(fontWeight = FontWeight.Bold), lead.length, lead.length + name.length)),
                    )
                } else {
                    AnnotatedString(keepWords(state.headline))
                }
                BasicText(
                    title,
                    Modifier.clearAndSetSemantics {
                        contentDescription = spoken
                        heading()
                    },
                    style = textStyle(TextSize.title3, p.displayWeight, p.onBlock).copy(letterSpacing = (-0.3).sp),
                )
                if (approach != null) {
                    Label("${state.currentStationLabel}은 ${state.currentStationName}입니다", TextSize.subheadline, FontWeight.Medium, p.onBlock)
                    state.fastTransferDoor?.let { door ->
                        Label("빠른 환승 $door · ${FastTransfer.describe(door)}", TextSize.body, FontWeight.SemiBold, p.onBlock)
                    }
                }
                AnimatedVisibility(state.pickedAutomatically && phase is Phase.Waiting) {
                    state.train?.let { train ->
                        Label("✓ ${train.terminus}행 자동 선택 · 열차번호 ${train.id}", TextSize.subheadline, FontWeight.SemiBold, p.onBlock)
                    }
                }
                Label(state.subheadline, TextSize.footnote, color = p.onBlock)
                // 갈아타는 경로면 환승역에 닿는 시각도 함께 적는다.
                if (onTrain && !state.isLastLeg) {
                    Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Swap, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(16.dp))
                        Spacer(Modifier.width(6.dp))
                        Label("${state.leg.destName} 환승", TextSize.subheadline, color = p.onBlock, modifier = Modifier.weight(1f), maxLines = 1)
                        Spacer(Modifier.width(8.dp))
                        BasicText(
                            clock(context, state.secondsToLegEnd),
                            style = textStyle(TextSize.subheadline, FontWeight.Medium, p.onBlock).copy(fontFeatureSettings = "tnum"),
                            maxLines = 1,
                        )
                    }
                }
            }
        },
    )
}

// 이전 역 · 이번 역 · 다음 역. 열차를 골랐으면 열차가 서거나 다음에 설 역이, 아니면 타는 역이 가운데에 온다.
@Composable
private fun Sign(state: TripState) {
    val strip = state.strip()
    val line = state.leg.line
    val current = strip.indexOf(state.currentStation).takeIf { it >= 0 } ?: state.focusIndex()
    val at = (if (state.phase == Phase.Arrived) strip.size - 1 else current).coerceIn(0, strip.size - 1)
    fun name(i: Int): String? = strip.getOrNull(i)?.let { line.stations[it] }
    StationSign(
        previous = name(at - 1) ?: neighbor(state.leg, strip[at], forward = false),
        current = name(at) ?: state.currentStationName,
        next = name(at + 1) ?: neighbor(state.leg, strip[at], forward = true),
        line = line,
        betweenStops = state.phase != Phase.Arrived && state.betweenStops,
        modifier = Modifier.padding(horizontal = 16.dp),
    )
}

// 노선 띠 밖의 이웃 역 (타는 역의 앞 역, 내릴 역의 다음 역).
private fun neighbor(leg: Leg, index: Int, forward: Boolean): String? {
    val line = leg.line
    val n = line.stations.size
    val raw = index + if (forward == leg.increasing) 1 else -1
    if (line.isLoop) return line.stations[(raw % n + n) % n]
    return line.stations.getOrNull(raw)
}

// MARK: - 노선 그림

// 구간 탭, 빠른 환승, 그리고 열차가 올라간 노선.
@Composable
private fun TrackCard(state: TripState, approaching: Boolean, onPreview: (Int) -> Unit, onSelect: (String) -> Unit) {
    val p = LocalPalette.current
    // 지금 노선 그림으로 보고 있는 구간
    val shown = (state.previewIndex ?: state.legIndex).coerceIn(0, state.legs.size - 1)
    Column(
        Modifier.padding(horizontal = 16.dp).fillMaxWidth().hairlineCard().padding(vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (state.legs.size > 1) LegTabs(state, shown, onPreview)

        // 구간마다 글의 길이와 줄 수가 달라도 탭을 바꿀 때 카드 높이가 변하지 않게,
        // 모든 구간의 것을 겹쳐 놓아 가장 큰 것만큼 자리를 잡고 보고 있는 구간만 드러낸다.
        Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
            for (index in state.legs.indices) LegHeader(state, index, approaching, Modifier.shownOnly(index == shown))
        }

        TrainTrack(state, shown, onSelect = onSelect)

        Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
            for (index in state.legs.indices) Label(trackHint(state, index), TextSize.caption, modifier = Modifier.shownOnly(index == shown))
        }
    }
}

// 자리는 차지하되 보이지 않게 한다. 화면 읽기에서도 뺀다.
private fun Modifier.shownOnly(shown: Boolean): Modifier = if (shown) this else alpha(0f).clearAndSetSemantics {}

// 구간 하나의 설명: 노선과 방면, 정거장 수, 실시간 표시, 그리고 타고 있는 구간이면 빠른 환승.
@Composable
private fun LegHeader(state: TripState, index: Int, approaching: Boolean, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    val leg = state.legs[index]
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        // 글씨가 커서 한 줄에 다 들어가지 않으면 구간 설명이 줄을 바꾼다.
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            LineBadge(leg.line, compact = true)
            Spacer(Modifier.width(8.dp))
            Label(
                "${leg.line.name} · ${leg.line.label(leg.increasing, leg.board)} · ${leg.stops}정거장",
                TextSize.footnote, FontWeight.Medium, modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(8.dp))
            LiveIndicator(state)
        }

        val door = state.fastTransferDoor
        if (!approaching && index == state.legIndex && door != null) {
            val p2 = keepWords("빠른 환승 ")
            Row(
                Modifier.clearAndSetSemantics {
                    contentDescription = "${state.leg.destName}역 빠른 환승은 ${FastTransfer.describe(door)}"
                },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Walk, contentDescription = null, tint = p.ink, modifier = Modifier.size(15.dp))
                Spacer(Modifier.width(6.dp))
                BasicText(
                    AnnotatedString(
                        p2 + door + keepWords(" · ${FastTransfer.describe(door)}"),
                        listOf(AnnotatedString.Range(SpanStyle(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), p2.length, p2.length + door.length)),
                    ),
                    style = textStyle(TextSize.footnote, color = p.ink),
                )
            }
        }
    }
}

private fun trackHint(state: TripState, shown: Int): String = when {
    shown > state.legIndex -> "갈아탈 구간을 미리 보고 있습니다. 환승역에 도착하면 이동 시간을 고려해 열차를 자동으로 고릅니다."
    shown < state.legIndex -> "이미 지나온 구간입니다."
    state.train == null -> "노선 위의 열차를 누르면 그 열차로 안내합니다. 이미 탔다면 타고 있는 열차를 누르세요."
    else -> "다른 열차를 누르면 그 열차로 바꿉니다."
}

// 실제 위치를 받고 있는지. 갱신이 한동안 없으면 점이 꺼진다.
@Composable
private fun LiveIndicator(state: TripState) {
    val p = LocalPalette.current
    val now by produceState(Instant.now()) {
        while (true) {
            delay(5000)
            value = Instant.now()
        }
    }
    // 한도를 넘은 뒤에는 방금 받은 위치가 있어도 더 갱신되지 않으므로 실시간이라고 하지 않는다.
    val age = state.lastUpdated?.let { Duration.between(it, now).seconds.coerceAtLeast(0) }
    val fresh = !state.recovering && state.errorMessage == null && state.phase != Phase.Lost && !state.quotaExceeded && age != null && age < 45
    val status = if (fresh) "실시간" else if (state.quotaExceeded) "갱신 멈춤" else if (state.recovering) "예상 안내" else "확인 중"
    Row(
        Modifier.background(p.surfaceSoft, CircleShape).padding(horizontal = 10.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).background(if (fresh) p.success else p.hairline, CircleShape))
        Spacer(Modifier.width(5.dp))
        BasicText(
            status + when {
                age == null -> ""
                age < 60 -> " · ${age}초 전"
                else -> " · ${age / 60}분 전"
            },
            style = textStyle(TextSize.caption2, color = p.ink).copy(fontFamily = FontFamily.Monospace, letterSpacing = 0.4.sp),
            maxLines = 1,
        )
    }
}

// 구간마다 탭 하나. 누르면 그 구간의 노선과 열차를 본다. 보고 있는 탭은 검게 채우고, 노선은 색 점으로 알린다.
@Composable
private fun LegTabs(state: TripState, shown: Int, onPreview: (Int) -> Unit) {
    val p = LocalPalette.current
    val scroll = rememberScrollState()
    // 탭마다 놓인 자리(왼쪽 끝, 너비). 보고 있는 탭을 가운데로 가져오는 데 쓴다.
    val spots = remember(state.legs.size) { IntArray(state.legs.size * 2) }
    LaunchedEffect(shown) {
        val center = spots[shown * 2] + spots[shown * 2 + 1] / 2
        scroll.animateScrollTo((center - scroll.viewportSize / 2).coerceAtLeast(0))
    }
    Row(Modifier.fillMaxWidth().horizontalScroll(scroll).padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        state.legs.forEachIndexed { index, leg ->
            val selected = index == shown
            val color = if (selected) p.onInk else p.ink
            val spoken = "${leg.line.name} ${leg.boardName}에서 ${leg.destName}까지" + if (index == state.legIndex) ", 지금 구간" else ""
            Row(
                Modifier
                    .onPlaced {
                        spots[index * 2] = it.positionInParent().x.roundToInt()
                        spots[index * 2 + 1] = it.size.width
                    }
                    .alpha(if (index < state.legIndex && !selected) 0.5f else 1f)
                    .clip(CircleShape)
                    .background(if (selected) p.ink else p.surfaceSoft)
                    .pressClickable(wash = color, role = Role.Tab) { onPreview(index) }
                    .padding(horizontal = 14.dp, vertical = 8.dp)
                    .clearAndSetSemantics {
                        contentDescription = spoken
                        this.selected = selected
                    },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Box(Modifier.size(8.dp).background(rgb(leg.line.hex), CircleShape))
                Label(leg.boardName, TextSize.footnote, FontWeight.Medium, color, maxLines = 1)
                Icon(TripIcons.ArrowRight, contentDescription = null, tint = color, modifier = Modifier.size(11.dp))
                Label(leg.destName, TextSize.footnote, FontWeight.Medium, color, maxLines = 1)
                if (index < state.legIndex) Icon(TripIcons.Check, contentDescription = null, tint = color, modifier = Modifier.size(12.dp))
                if (index == state.legIndex) Icon(Icons.Train, contentDescription = null, tint = color, modifier = Modifier.size(12.dp))
            }
        }
    }
}

// 역과 상태는 구간이 바뀔 때마다 다시 고르게 한다.
@Composable
private fun TripTools(state: TripState, tracker: TripTracker, live: (() -> Unit) -> Unit) {
    val leg = state.leg
    var position by remember(tracker, state.legIndex) {
        mutableStateOf(if (state.simple) leg.stops - state.stopsToLegEnd else 0)
    }
    val station = leg.path[position.coerceIn(0, leg.stops)]
    val name = leg.line.stations[station]
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (state.boarded && (state.simple || state.sleeping)) {
            TripCountdown(state)
        }
        if (state.simple) {
            Label("실시간 지연과 급행은 반영되지 않아요. 각 구간에서 열차가 출발할 때 눌러 주세요.", TextSize.footnote)
        }
        if (state.simple) {
            TripStationMenu(state, name) { position = it }
            run {
                Pill(if (position == 0 && !state.boarded) "지금 출발" else "${name}역 출발로 맞추기", PillKind.PRIMARY) {
                    live { tracker.depart(position, Instant.now()) }
                }
                if (state.boarded) {
                    Pill("${leg.destName}역에 도착했어요", PillKind.SECONDARY, compact = true) { live { tracker.confirmArrival() } }
                }
            }
        }
        // 켜는 단추는 ‘더 보기’ 시트에 있다. 끄는 단추는 깨자마자 바로 누를 수 있게 화면에 둔다.
        if (state.sleeping) {
            Pill("깨어 있어요 · 수면 모드 끄기", PillKind.SECONDARY, compact = true) {
                live { tracker.setSleeping(false, Instant.now()) }
            }
            run {
                Label("매 역 알림은 잠시 쉽니다. 예상 도착 3정거장 전과 1정거장 전, 45초 전과 20초 전에 알립니다. 기본 알림과 겹치는 정거장은 건너뜁니다. 무음·방해 금지 모드에서는 소리가 나지 않을 수 있어요.", TextSize.footnote)
            }
        }
    }
}

@Composable
private fun TripCountdown(state: TripState) {
    val p = LocalPalette.current
    val leg = state.leg
    val now by produceState(Instant.now()) {
        while (true) {
            delay(1000)
            value = Instant.now()
        }
    }
    val left = state.timeLeft(now)
    Column(Modifier.fillMaxWidth().colorBlock(p.blockArrival).padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Eyebrow("${leg.destName}역 ${if (state.isLastLeg) "하차" else "환승"}까지 · 예상", color = p.onBlock)
        Label(if (left > 0) "%d:%02d".format(left / 60, left % 60) else "역 이름을 확인하세요",
            if (left > 0) LARGE_TITLE else TextSize.title3, p.displayWeight, p.onBlock)
        if (left > 0 && !state.recovering) {
            Label("${state.displayStops(now)}정거장 남음", TextSize.title3, p.detailWeight, p.onBlock)
        }
    }
}

@Composable
private fun TripStationMenu(state: TripState, name: String, onSelect: (Int) -> Unit) {
    val leg = state.leg
    var menu by remember(leg) { mutableStateOf(false) }
    Box {
        Pill("현재 역 · $name ▾", PillKind.SECONDARY, compact = true) { menu = true }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            val count = if (state.simple) leg.stops else leg.stops + 1
            repeat(count) { i ->
                DropdownMenuItem(text = { Label(leg.line.stations[leg.path[i]]) },
                    onClick = { onSelect(i); menu = false })
            }
        }
    }
}

// MARK: - 도착 예상

// 값이 바뀌면 옛 글자가 위로 빠지고 새 글자가 아래에서 올라오는 글씨
@Composable
private fun RollingText(text: String, modifier: Modifier, style: androidx.compose.ui.text.TextStyle) {
    AnimatedContent(
        text,
        modifier,
        transitionSpec = {
            (slideInVertically(tween(240)) { it / 2 } + fadeIn(tween(240)))
                .togetherWith(slideOutVertically(tween(200)) { -it / 2 } + fadeOut(tween(160)))
                .using(SizeTransform(clip = false))
        },
        label = "rolling-text",
    ) { shown -> BasicText(shown, style = style, maxLines = 1) }
}

// 지금부터 `seconds`초 뒤의 시각. 기기의 12·24시간 설정을 따른다. ("오후 11:31")
private fun clock(context: Context, seconds: Double): String =
    DateFormat.getTimeFormat(context).format(Date(System.currentTimeMillis() + (seconds * 1000).toLong()))

// 초까지 적은 시각. ("오후 11:18:05")
private fun clockWithSeconds(context: Context, at: Instant): String {
    val locale = Locale.getDefault()
    val pattern = DateFormat.getBestDateTimePattern(locale, if (DateFormat.is24HourFormat(context)) "Hms" else "hmsa")
    return SimpleDateFormat(pattern, locale).format(Date(at.toEpochMilli()))
}

private fun minutes(seconds: Double): Int = maxOf(1, (seconds / 60).roundToInt())

// MARK: - 경고와 안내

// 하루 조회 한도를 넘어 열차 위치를 받지 못할 때의 경고
@Composable
private fun QuotaBanner(state: TripState) {
    val p = LocalPalette.current
    val limit = "열차 위치는 인증키 하나로 하루 ${String.format(Locale.KOREA, "%,d", SeoulTrainService.DAILY_QUOTA)}번까지만 받을 수 있고, 내일 다시 받을 수 있습니다."
    val detail = if (state.boarded) {
        "$limit 화면의 열차는 마지막으로 받은 위치에서 어림한 것입니다. 알림은 예상 시각에 울리니 역 이름을 직접 확인해 주세요."
    } else {
        "$limit 지금은 열차 위치를 받지 못해 승차·하차 알림이 울리지 않습니다."
    }
    Row(
        Modifier.padding(horizontal = 16.dp).fillMaxWidth().colorBlock(p.blockAlert, 16.dp).padding(16.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.Top,
    ) {
        Icon(Icons.Warning, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Label("오늘 실시간 조회 횟수를 모두 썼습니다", TextSize.body, FontWeight.SemiBold, p.onBlock)
            Label(detail, TextSize.footnote, color = p.onBlock)
        }
    }
}

// 알림이 꺼져 있을 때의 안내. 이 화면에서 강조색 버튼을 쓰는 한 곳이다.
@Composable
private fun NotificationBanner() {
    val p = LocalPalette.current
    val context = LocalContext.current
    Row(
        Modifier.padding(horizontal = 16.dp).fillMaxWidth().colorBlock(p.blockNotice, 16.dp).padding(start = 16.dp, end = 12.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(TripIcons.BellOff, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(10.dp))
        Label("알림이 꺼져 있어 하차 알림이 울리지 않습니다.", TextSize.footnote, color = p.onBlock, modifier = Modifier.weight(1f))
        Spacer(Modifier.width(10.dp))
        Pill("켜기", PillKind.PROMO, compact = true) {
            // 이 앱의 알림 설정 화면을 연다.
            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                context.startActivity(intent)
            } catch (_: Exception) {
                // 알림 설정 화면이 없는 기기
            }
        }
    }
}

// 경로 기준 고르기. 고른 것은 검게 채운다.
@Composable
private fun RouteChooser(host: TripHost) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(minOf(p.radiusLarge, 20.dp))
    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            for (option in host.routeOptions) {
                val selected = option.kind == host.routeKind
                val color = if (selected) p.onInk else p.ink
                val detail = "약 ${minutes(option.seconds)}분 · ${if (option.transfers == 0) "환승 없음" else "환승 ${option.transfers}회"}"
                Column(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(shape)
                        .background(if (selected) p.ink else p.surfaceSoft)
                        .pressClickable(wash = color, role = Role.Tab) { host.chooseRoute(option.kind) }
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                        .clearAndSetSemantics {
                            contentDescription = "${option.kind.title}, ${detail.replace(" · ", ", ")}"
                            this.selected = selected
                        },
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Label(option.kind.title, TextSize.subheadline, FontWeight.SemiBold, color)
                    Label(detail, TextSize.footnote, color = color)
                }
            }
        }
        Label("열차를 기다리는 시간은 뺀 값입니다. 고른 기준은 다음 안내에도 적용됩니다.", TextSize.caption2, modifier = Modifier.padding(horizontal = 4.dp))
    }
}

// MARK: - 열차 목록

@Composable
private fun TrainSection(
    state: TripState,
    onTrain: Boolean,
    usesSampleKey: Boolean,
    showsAll: Boolean,
    onToggleAll: () -> Unit,
    onSelect: (String) -> Unit,
    onReselect: () -> Unit,
) {
    val p = LocalPalette.current
    val leg = state.leg
    val line = leg.line
    val train = state.train
    // 목록이 고른 열차 한 장으로 줄어들고, ‘다시 고르기’를 누르면 다시 목록으로 펼쳐진다.
    AnimatedContent(
        onTrain,
        Modifier.fillMaxWidth().padding(horizontal = 16.dp),
        transitionSpec = {
            (fadeIn(tween(240, delayMillis = 60)) togetherWith fadeOut(tween(140)))
                .using(SizeTransform(clip = false) { _, _ -> spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow) })
        },
        label = "train-section",
    ) { showsTrain ->
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (showsTrain && train != null) {
            SectionHeader(if (state.recovering) "마지막으로 확인한 열차" else if (state.boarded) "타고 있는 열차" else "기다리는 열차")
            Row(Modifier.fillMaxWidth().hairlineCard().padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(36.dp).background(rgb(line.hex), CircleShape), contentAlignment = Alignment.Center) {
                    Icon(Icons.Train, contentDescription = null, tint = if (line.darkTextOnBadge) Color.Black else Color.White, modifier = Modifier.size(18.dp))
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Label("${train.terminus}행", weight = FontWeight.Medium, maxLines = 1, modifier = Modifier.weight(1f, fill = false))
                        TrainTags(train, uncertain = state.expressNeedsCheck)
                    }
                    Label("${line.stations[train.stationIndex]} ${train.status.text} · 열차번호 ${train.id}", TextSize.footnote)
                }
                Spacer(Modifier.width(8.dp))
                // 열차를 잘못 골랐을 때, 타기 전 상태로 돌아가 다시 고르는 버튼.
                Pill("다시 고르기", PillKind.SECONDARY, compact = true, onClick = onReselect)
            }
        } else {
            SectionHeader("${leg.boardName}역으로 오는 ${line.name} ${line.label(leg.increasing, leg.board)} 열차")
            val all = state.candidates
            if (all.isEmpty()) {
                Row(Modifier.fillMaxWidth().hairlineCard().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (state.lastUpdated == null && state.errorMessage == null) {
                        CircularProgressIndicator(Modifier.size(18.dp), color = p.ink, strokeWidth = 2.dp)
                        Spacer(Modifier.width(10.dp))
                    }
                    Label(emptyCandidatesText(state, usesSampleKey), TextSize.footnote, modifier = Modifier.weight(1f))
                }
            } else {
                // 한 장에 모으고 가는 선으로 나눈다. 고른 열차에는 체크가 붙는다.
                // 먼 열차까지 늘어놓으면 화면이 길어지므로 먼저 올 것만 보이고, 나머지는 눌러서 펼친다.
                // 고른 열차는 접어 두어도 보인다.
                val visible = if (showsAll) all else all.filterIndexed { i, candidate -> i < SHOWN_TRAINS || candidate.id == state.trainNo }
                Column(Modifier.fillMaxWidth().animateContentSize().hairlineCard()) {
                    visible.forEachIndexed { i, candidate ->
                        if (i > 0) RowRule()
                        CandidateRow(state, candidate) { onSelect(candidate.id) }
                    }
                    if (all.size > visible.size || (showsAll && all.size > SHOWN_TRAINS)) {
                        RowRule()
                        Row(
                            Modifier.fillMaxWidth().pressClickable(wash = p.ink, onClick = onToggleAll).padding(horizontal = 16.dp, vertical = 13.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Label(
                                if (showsAll) "접기" else "뒤에 오는 열차 ${all.size - visible.size}대 더 보기",
                                TextSize.subheadline, FontWeight.Medium, modifier = Modifier.weight(1f),
                            )
                            Spacer(Modifier.width(8.dp))
                            Icon(if (showsAll) TripIcons.ChevronUp else TripIcons.ChevronDown, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp))
                        }
                    }
                }
            }
        }
    }
    }
}

private fun emptyCandidatesText(state: TripState, usesSampleKey: Boolean): String {
    if (state.lastUpdated == null) return if (state.errorMessage == null) "열차 위치를 불러오는 중…" else "열차 위치를 아직 받지 못했습니다."
    if (usesSampleKey) return "지금 보이는 열차가 없습니다. 샘플 키로는 노선당 5대만 보여서 그럴 수 있습니다. 잠시 뒤 다시 확인합니다."
    return "지금 보이는 열차가 없습니다. 잠시 뒤 자동으로 다시 확인합니다."
}

@Composable
private fun CandidateRow(state: TripState, candidate: Candidate, onClick: () -> Unit) {
    val p = LocalPalette.current
    val leg = state.leg
    val line = leg.line
    val train = candidate.train
    val wait = line.seconds(train.stationIndex, leg.board, leg.increasing, train)
    // 서버가 알려 준 도착 예정은 굵게, 어림값은 "약"을 붙여 가늘게 적는다.
    val measured = state.arrival(train)
    val chosen = candidate.id == state.trainNo
    Row(
        Modifier
            .fillMaxWidth()
            .pressClickable(wash = p.ink, feedback = HapticFeedbackType.ContextClick, onClickLabel = "이 열차로 안내를 시작합니다", onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 13.dp)
            .semantics(mergeDescendants = true) { selected = chosen },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Label(if (candidate.stops == 0) "곧 도착" else "${candidate.stops}정거장 전", weight = FontWeight.Medium, maxLines = 1)
                TrainTags(train, uncertain = !candidate.express.isReliable)
            }
            Label("${train.terminus}행 · ${line.stations[train.stationIndex]} ${train.status.text}", TextSize.footnote)
            if (!candidate.express.isReliable) {
                Label("${leg.destName}역에 서는 급행인지 확인하고 타세요.", TextSize.caption, FontWeight.Medium)
            }
        }
        Spacer(Modifier.width(12.dp))
        if (measured != null && (measured >= 45 || candidate.stops > 0)) {
            BasicText("${minutes(measured)}분 후", style = textStyle(TextSize.body, FontWeight.SemiBold, p.ink).copy(fontFeatureSettings = "tnum"), maxLines = 1)
        } else if (candidate.stops > 0) {
            BasicText("약 ${minutes(wait)}분", style = textStyle(TextSize.body, p.detailWeight, p.ink).copy(fontFeatureSettings = "tnum"), maxLines = 1)
        }
        // 고른 열차가 있을 때만 체크 자리를 둔다.
        if (state.trainNo != null) {
            Spacer(Modifier.width(12.dp))
            Icon(TripIcons.Check, contentDescription = if (chosen) "고른 열차" else null, tint = p.ink, modifier = Modifier.size(20.dp).alpha(if (chosen) 1f else 0f))
        }
    }
}

// 열차에 붙는 딱지들: 급행·특급, 막차, 그리고 내릴 역에 서는지 확인이 필요한 급행.
@Composable
private fun TrainTags(train: Train, uncertain: Boolean) {
    if (train.isExpress) Tag(if (train.isLimited) "특급" else "급행", TagKind.SOLID)
    if (train.isLast) Tag("막차", TagKind.OUTLINE)
    if (uncertain) Tag("정차 확인", TagKind.ALERT)
}

private enum class TagKind {
    // 검게 채운 것: 급행·특급
    SOLID,

    // 테두리만: 막차
    OUTLINE,

    // 강조색: 꼭 확인해야 하는 것
    ALERT,
}

// 열차에 붙는 작은 딱지
@Composable
private fun Tag(text: String, kind: TagKind) {
    val p = LocalPalette.current
    val background = when (kind) {
        TagKind.SOLID -> p.ink
        TagKind.ALERT -> p.accent
        TagKind.OUTLINE -> Color.Transparent
    }
    val color = when (kind) {
        TagKind.SOLID -> p.onInk
        TagKind.ALERT -> p.onAccent
        TagKind.OUTLINE -> p.ink
    }
    Box(
        Modifier.background(background, CircleShape)
            .then(if (kind == TagKind.OUTLINE) Modifier.border(1.dp, p.ink, CircleShape) else Modifier)
            .padding(horizontal = 7.dp, vertical = 2.dp),
    ) {
        BasicText(text, style = textStyle(TextSize.caption2, FontWeight.SemiBold, color), maxLines = 1)
    }
}

// MARK: - 그 아래

// 놓치면 안 되는 경고만 화면에 남긴다. 갱신 시각과 다시 확인 단추는 ‘더 보기’ 시트에 있다.
@Composable
private fun Warnings(state: TripState) {
    val p = LocalPalette.current
    val message = state.errorMessage
    val age = state.dataAge
    if (state.quotaExceeded) {
        // 화면 맨 위의 경고가 대신 알린다.
    } else if (message != null) {
        Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Warning, contentDescription = null, tint = warningRed(), modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(6.dp))
            Label(message, TextSize.footnote, color = warningRed(), modifier = Modifier.weight(1f, fill = false))
        }
    } else if (age != null && age >= 120) {
        Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Clock, contentDescription = null, tint = p.ink, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(6.dp))
            Label(
                "열차 위치가 ${(age / 60).toInt()}분 전 정보입니다. 실제 위치는 더 앞일 수 있습니다.",
                TextSize.footnote, FontWeight.Medium, modifier = Modifier.weight(1f, fill = false),
            )
        }
    }
}

// 마지막으로 갱신한 시각과 지금 다시 확인하는 단추
@Composable
private fun RefreshRow(state: TripState, onRefresh: () -> Unit) {
    val p = LocalPalette.current
    val context = LocalContext.current
    Row(Modifier.fillMaxWidth().hairlineCard().padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        val updated = state.lastUpdated
        BasicText(
            if (updated != null) "${clockWithSeconds(context, updated)} 갱신" else "아직 열차 위치를 받지 못했습니다",
            Modifier.weight(1f),
            style = textStyle(TextSize.footnote, color = p.ink).copy(fontFeatureSettings = "tnum"), maxLines = 1,
        )
        Spacer(Modifier.width(10.dp))
        // 하루 호출 한도를 아끼려고 직전 갱신 뒤 잠시 막았다가 다시 누를 수 있게 한다.
        val canRefresh by produceState(state.canRefreshManually(), state.lastUpdated, state.isRefreshing, state.phase) {
            value = state.canRefreshManually()
            val last = state.lastUpdated
            if (!value && last != null && !state.isRefreshing && state.phase != Phase.Arrived) {
                delay((5100 - Duration.between(last, Instant.now()).toMillis()).coerceAtLeast(0))
                value = state.canRefreshManually()
            }
        }
        Box(
            Modifier.size(34.dp)
                .clip(CircleShape)
                .background(p.surfaceSoft)
                .clickable(enabled = canRefresh, role = Role.Button, onClick = onRefresh)
                .alpha(if (canRefresh) 1f else 0.4f)
                .clearAndSetSemantics { contentDescription = "지금 다시 확인" },
            contentAlignment = Alignment.Center,
        ) {
            if (state.isRefreshing) {
                CircularProgressIndicator(Modifier.size(14.dp), color = p.ink, strokeWidth = 2.dp)
            } else {
                Icon(TripIcons.Refresh, contentDescription = null, tint = p.ink, modifier = Modifier.size(17.dp))
            }
        }
    }
}

// 안내 중에 덜 쓰는 기능을 모아 둔 시트. 화면에 늘 놓아 두지 않고 필요할 때만 올린다.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TripMoreSheet(
    state: TripState,
    host: TripHost,
    onDismiss: () -> Unit,
    onNextTrain: (String) -> Unit,
    onSleep: () -> Unit,
    onRefresh: () -> Unit,
) {
    val p = LocalPalette.current
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = p.canvas, contentColor = p.ink) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Label("더 보기", TextSize.body, p.displayWeight, modifier = Modifier.semantics { heading() })
            // 누르면 한 일이 화면에 바로 보이도록 시트를 내린다.
            state.nextTrain(Instant.now())?.let { next ->
                Pill("다음 열차로 변경 · ${next.train.terminus}행 ${next.id}", PillKind.SECONDARY, Modifier.fillMaxWidth()) {
                    onNextTrain(next.id)
                    onDismiss()
                }
            }
            if (state.sleeping || state.canStartSleep(Instant.now())) {
                Pill(if (state.sleeping) "깨어 있어요 · 수면 모드 끄기" else "수면 모드 켜기", PillKind.SECONDARY, Modifier.fillMaxWidth()) {
                    onSleep()
                    onDismiss()
                }
                if (!state.sleeping) Label("매 역 알림은 쉬고, 내릴 역이 가까워질 때만 알립니다.", TextSize.caption)
            }
            val saved = host.isFavorite(state.originName, state.destName, state.via)
            Pill(
                if (saved) "즐겨찾기에서 이 경로 빼기" else "이 경로를 즐겨찾기에 추가",
                PillKind.SECONDARY, Modifier.fillMaxWidth(), icon = if (saved) Icons.Star else TripIcons.StarOutline,
            ) { host.toggleFavorite(state.originName, state.destName, state.via) }
            if (!state.simple) {
                RefreshRow(state, onRefresh)
                Label("“약”이 붙은 시각은 역 사이 평균 운행 시간으로 어림한 값입니다.", TextSize.caption)
            }
        }
    }
}

@Composable
private fun FavoriteButton(host: TripHost, state: TripState, modifier: Modifier = Modifier) {
    val saved = host.isFavorite(state.originName, state.destName, state.via)
    Pill(
        if (saved) "즐겨찾기에서 이 경로 빼기" else "이 경로를 즐겨찾기에 추가",
        PillKind.SECONDARY, modifier, compact = true, icon = if (saved) Icons.Star else TripIcons.StarOutline,
    ) { host.toggleFavorite(state.originName, state.destName, state.via) }
}

@Composable
private fun ArrivedActions(host: TripHost, state: TripState) {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Pill("닫기", PillKind.PRIMARY, Modifier.padding(horizontal = 16.dp).fillMaxWidth()) { host.endTrip() }
        FavoriteButton(host, state)
    }
}

// MARK: - 앱 안의 알림 배너

// 앱이 열려 있을 때 시스템 배너 대신 띄우는 알림. 앱의 화면 모드(다크·라이트)를 따른다.
@Composable
private fun BannerOverlay(host: TripHost, modifier: Modifier) {
    val banner = host.banner
    // 사라지는 동안에도 마지막 배너의 글이 보이게 남겨 둔다.
    val kept = remember { arrayOfNulls<InAppBanner>(1) }
    if (banner != null) kept[0] = banner
    AnimatedVisibility(
        visible = banner != null,
        modifier = modifier,
        enter = slideInVertically { -it } + fadeIn(),
        exit = slideOutVertically { -it } + fadeOut(),
    ) {
        kept[0]?.let { BannerCard(it, host::dismissBanner) }
    }
}

@Composable
private fun BannerCard(banner: InAppBanner, dismiss: () -> Unit) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(p.radiusLarge)
    Row(
        Modifier
            .padding(start = 12.dp, end = 12.dp, top = 4.dp)
            .fillMaxWidth()
            // 화면 위에 떠 있는 것이라 여기에만 짙은 그림자를 둔다.
            .shadow(12.dp, shape)
            .clip(shape)
            .background(p.card)
            .border(1.dp, p.hairline, shape)
            // 위로 밀어 올리거나 눌러서 닫는다.
            .pointerInput(banner.id) {
                var moved = 0f
                detectVerticalDragGestures(onDragStart = { moved = 0f }, onDragEnd = { if (moved < -10f) dismiss() }) { _, amount -> moved += amount }
            }
            .clickable(onClickLabel = "닫기", onClick = dismiss)
            .padding(16.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(36.dp).background(p.ink, CircleShape), contentAlignment = Alignment.Center) {
            Icon(Icons.Bell, contentDescription = null, tint = p.onInk, modifier = Modifier.size(18.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Label(banner.title, TextSize.subheadline, FontWeight.SemiBold)
            Label(banner.body, TextSize.footnote)
        }
    }
}

// MARK: - 역 고르기

// 안내 중에 출발역·경유역을 바꿀 때 쓰는 간단한 역 검색. 이름이나 초성으로 찾는다.
@Composable
private fun TripStationPicker(title: String, prompt: String, exclude: String?, onBack: () -> Unit, onSelect: (String) -> Unit) {
    val p = LocalPalette.current
    val field = rememberTextFieldState()
    val query = field.text.toString()
    val focus = remember { FocusRequester() }
    // 화면이 뜨면 바로 자판을 올린다.
    LaunchedEffect(Unit) { focus.requestFocus() }
    val results = remember(query, exclude) { StationDirectory.search(query).map { it.name }.filter { it != exclude } }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        TopBar(title, onBack, backLabel = "닫기")
        SearchField(
            field, prompt,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
            focusRequester = focus,
            // 결과가 하나뿐이면 바로 고른다.
            onSubmit = { if (results.size == 1) onSelect(results[0]) },
        )
        if (results.isEmpty()) {
            Label(
                "‘$query’와 맞는 역이 없습니다. 역 이름의 일부나 초성(예: ㄱㄴ)으로 찾아보세요.",
                TextSize.subheadline, modifier = Modifier.padding(horizontal = 24.dp, vertical = 32.dp),
            )
        } else {
            LazyColumn(Modifier.fillMaxSize().imePadding()) {
                items(results, key = { it }) { name ->
                    Column(Modifier.clickable { onSelect(name) }) {
                        StationRow(name, Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 13.dp))
                        HorizontalDivider(Modifier.padding(start = 20.dp), color = p.hairline)
                    }
                }
            }
        }
    }
}

// MARK: - 이 화면에서 쓰는 모양들

// 구역을 알리는 작은 이름표. 길면 줄을 바꾼다.
@Composable
private fun SectionHeader(text: String) {
    BasicText(
        keepWords(text),
        Modifier.padding(horizontal = 4.dp).semantics {
            contentDescription = text
            heading()
        },
        style = textStyle(TextSize.caption, FontWeight.Medium, LocalPalette.current.ink).copy(letterSpacing = 0.6.sp),
    )
}

// 열차 목록에서 줄 사이에 긋는 가는 선
@Composable
private fun RowRule() {
    Box(Modifier.padding(start = 16.dp).fillMaxWidth().height(1.dp).background(LocalPalette.current.hairline))
}

// 가는 테두리를 두른 카드
@Composable
private fun Modifier.hairlineCard(radius: Dp = LocalPalette.current.radiusLarge): Modifier =
    card(LocalPalette.current.card, radius, outlined = false).border(1.dp, LocalPalette.current.hairline, RoundedCornerShape(radius))

// 색 판. 그 안의 글씨는 테마가 정한 색 판 위 글씨 색(`onBlock`)으로 적는다.
@Composable
private fun Modifier.colorBlock(color: Color, radius: Dp = LocalPalette.current.radiusLarge): Modifier =
    card(color, radius, outlined = LocalPalette.current.blocksFollowScheme)

// 오류를 알리는 빨강
@Composable
private fun warningRed(): Color = if (LocalPalette.current.dark) rgb(0xFF453A) else rgb(0xFF3B30)

private enum class PillKind {
    // 글씨 색 바탕: 그 화면의 주된 동작
    PRIMARY,

    // 옅은 바탕: 그 밖의 동작
    SECONDARY,

    // 강조색 버튼. 한 화면에 하나만.
    PROMO,
}

// 알약 모양 버튼. `compact`는 줄 안에 놓는 작은 것이다.
@Composable
private fun Pill(text: String, kind: PillKind, modifier: Modifier = Modifier, compact: Boolean = false, icon: ImageVector? = null, onClick: () -> Unit) {
    val p = LocalPalette.current
    val background = when (kind) {
        PillKind.PRIMARY -> p.ink
        PillKind.SECONDARY -> p.surfaceSoft
        PillKind.PROMO -> p.accent
    }
    val color = when (kind) {
        PillKind.PRIMARY -> p.onInk
        PillKind.SECONDARY -> p.ink
        PillKind.PROMO -> p.onAccent
    }
    Row(
        modifier
            .heightIn(min = if (compact) 34.dp else 46.dp)
            .clip(CircleShape)
            .background(background)
            .pressClickable(wash = color, onClick = onClick)
            .padding(horizontal = if (compact) 14.dp else 20.dp, vertical = if (compact) 7.dp else 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        if (icon != null) {
            AnimatedContent(
                icon,
                transitionSpec = { (scaleIn(initialScale = 1.35f) + fadeIn()) togetherWith fadeOut() },
                label = "action-icon",
            ) { image ->
                Icon(image, contentDescription = null, tint = color, modifier = Modifier.size(if (compact) 14.dp else 18.dp))
            }
            Spacer(Modifier.width(6.dp))
        }
        // 버튼의 글씨는 둘레의 글보다 한 단계 굵게 해서, 옅은 바탕 위에서도 또렷하게 읽히게 한다.
        Label(text, if (compact) TextSize.footnote else TextSize.body, FontWeight.SemiBold, color, maxLines = 1)
    }
}

// 이 화면에서만 쓰는 아이콘. 모양은 Material Icons(Apache License 2.0)의 것이다.
private object TripIcons {
    private fun icon(name: String, path: String): ImageVector =
        ImageVector.Builder(name = name, defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
            .addPath(pathData = PathParser().parsePathString(path).toNodes(), fill = SolidColor(Color.Black))
            .build()

    val Check = icon("check", "M9,16.17L4.83,12l-1.42,1.41L9,19 21,7l-1.41,-1.41z")
    val More = icon("more", "M6,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2zM18,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2zM12,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2z")
    val ChevronDown = icon("chevron-down", "M16.59,8.59L12,13.17 7.41,8.59 6,10l6,6 6,-6z")
    val ChevronUp = icon("chevron-up", "M12,8l-6,6 1.41,1.41L12,10.83l4.59,4.58L18,14z")
    val ArrowRight = icon("arrow-right", "M12,4l-1.41,1.41L16.17,11H4v2h12.17l-5.58,5.59L12,20l8,-8z")
    val Refresh = icon(
        "refresh",
        "M17.65,6.35C16.2,4.9 14.21,4 12,4c-4.42,0 -7.99,3.58 -7.99,8s3.57,8 7.99,8c3.73,0 6.84,-2.55 7.73,-6h-2.08c-0.82,2.33 -3.04,4 -5.65,4 -3.31,0 -6,-2.69 -6,-6s2.69,-6 6,-6c1.66,0 3.14,0.69 4.22,1.78L13,11h7V4l-2.35,2.35z",
    )
    val StarOutline = icon(
        "star-outline",
        "M22,9.24l-7.19,-0.62L12,2 9.19,8.63 2,9.24l5.46,4.73L5.82,21 12,17.27 18.18,21l-1.63,-7.03L22,9.24zM12,15.4l-3.76,2.27 1,-4.28 -3.32,-2.88 4.38,-0.38L12,6.1l1.71,4.04 4.38,0.38 -3.32,2.88 1,4.28L12,15.4z",
    )
    val BellOff = icon(
        "bell-off",
        "M20,18.69L7.84,6.14 5.27,3.49 4,4.76l2.8,2.8v0.01c-0.52,0.99 -0.8,2.16 -0.8,3.42v5l-2,2v1h13.73l2,2L21,19.72l-1,-1.03zM12,22c1.11,0 2,-0.89 2,-2h-4c0,1.11 0.89,2 2,2z" +
            "M18,14.68L18,11c0,-3.08 -1.64,-5.64 -4.5,-6.32L13.5,4c0,-0.83 -0.67,-1.5 -1.5,-1.5s-1.5,0.67 -1.5,1.5v0.68c-0.15,0.03 -0.29,0.08 -0.42,0.12 -0.1,0.03 -0.2,0.07 -0.3,0.11h-0.01c-0.01,0 -0.01,0 -0.02,0.01 -0.23,0.09 -0.46,0.2 -0.68,0.31 0,0 -0.01,0 -0.01,0.01L18,14.68z",
    )
}
