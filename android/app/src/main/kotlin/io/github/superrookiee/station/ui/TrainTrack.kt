package io.github.superrookiee.station.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.trip.TripState
import java.time.Instant
import kotlinx.coroutines.delay
import androidx.compose.ui.hapticfeedback.HapticFeedbackType

// 역 이름판. 가운데에 이번 역, 양옆에 이전 역과 다음 역을 둔다. 열차는 왼쪽에서 오른쪽으로 간다.
@Composable
fun StationSign(previous: String?, current: String, next: String?, line: SubwayLine, betweenStops: Boolean, modifier: Modifier = Modifier) {
    val badge by animateColorAsState(rgb(line.hex), tween(300), label = "sign-line")
    val onBadge = if (line.darkTextOnBadge) Color.Black else Color.White
    val spoken = listOfNotNull(
        previous?.let { if (betweenStops) "출발한 역 $it" else "이전 역 $it" },
        if (betweenStops) "다음 역 $current" else "이번 역 $current",
        next?.let { if (betweenStops) "그다음 역 $it" else "다음 역 $it" },
    ).joinToString(", ")
    Box(modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }, contentAlignment = Alignment.Center) {
        Row(
            Modifier.fillMaxWidth().height(40.dp).background(badge, CircleShape).padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SignSide(previous, leading = true, color = onBadge, modifier = Modifier.weight(1f))
            Spacer(Modifier.width(150.dp))
            SignSide(next, leading = false, color = onBadge, modifier = Modifier.weight(1f))
        }
        Box(
            Modifier.size(width = 164.dp, height = 58.dp).background(Color.White, CircleShape).border(4.dp, badge, CircleShape).padding(horizontal = 18.dp),
            contentAlignment = Alignment.Center,
        ) {
            AnimatedContent(
                current,
                transitionSpec = {
                    (slideInHorizontally(tween(260)) { it } + fadeIn()) togetherWith
                        (slideOutHorizontally(tween(260)) { -it } + fadeOut())
                },
                contentAlignment = Alignment.Center,
                label = "station-name",
            ) { name ->
                val size = if (name.length <= 5) TextSize.title2 else if (name.length <= 7) TextSize.body else TextSize.footnote
                BasicText(
                    name,
                    style = textStyle(size, FontWeight.SemiBold, Color.Black).copy(letterSpacing = (-0.3).sp, textAlign = TextAlign.Center),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun SignSide(name: String?, leading: Boolean, color: Color, modifier: Modifier) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = if (leading) Arrangement.Start else Arrangement.End) {
        if (name == null) return@Row
        if (leading) {
            Triangle(pointsLeft = true, color = color)
            Spacer(Modifier.width(5.dp))
        }
        BasicText(
            name,
            Modifier.weight(1f, fill = false),
            style = textStyle(if (name.length <= 5) TextSize.subheadline else TextSize.caption, FontWeight.SemiBold, color),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (!leading) {
            Spacer(Modifier.width(5.dp))
            Triangle(pointsLeft = false, color = color)
        }
    }
}

// 진행 방향을 알리는 작은 세모
@Composable
private fun Triangle(pointsLeft: Boolean, color: Color) {
    Canvas(Modifier.size(8.dp)) {
        val path = Path()
        if (pointsLeft) {
            path.moveTo(size.width, 0f)
            path.lineTo(0f, size.height / 2)
            path.lineTo(size.width, size.height)
        } else {
            path.moveTo(0f, 0f)
            path.lineTo(size.width, size.height / 2)
            path.lineTo(0f, size.height)
        }
        path.close()
        drawPath(path, color)
    }
}

// 노선 그림의 치수
private val CELL = 66.dp

// 선이 놓이는 높이. 딱지를 두 줄로 쌓아야 하면 `RAISE`만큼 더 내린다.
private val TRACK_Y = 62.dp
private val RAISE = 34.dp
private val BELOW = 66.dp

// 옆으로 넘겨 볼 때 양 끝에 두는 여백
private val EDGE = 30.dp

// 노선 위에 놓을 열차 하나
private class Placed(
    val train: Train,
    val position: Double,
    // 앞 열차와 너무 가까워 딱지를 윗줄로 올렸는지
    val raised: Boolean,
)

// 열차를 왼쪽부터 놓으면서, 딱지가 앞 열차와 겹치면 윗줄로 올린다.
private fun place(state: TripState, legIndex: Int, strip: List<Int>, trains: List<Train>, at: Instant): List<Placed> {
    val last = doubleArrayOf(-10.0, -10.0)   // 줄마다 마지막으로 놓은 딱지의 자리
    return trains.mapNotNull { train -> state.position(train, legIndex, at, strip)?.let { train to it } }
        .sortedBy { it.second }
        .map { (train, position) ->
            val lane = if (position - last[0] >= 0.95) 0 else if (position - last[1] >= 0.95) 1 else 0
            last[lane] = position
            Placed(train, position, raised = lane == 1)
        }
}

private fun x(position: Double): Dp = CELL * (position.toFloat() + 0.5f)

// 경로의 한 구간을 가로 노선으로 그리고, 그 노선을 달리는 열차를 모두 올린다. 진행 방향은 항상 왼쪽에서 오른쪽이다.
// 지금 타는 구간이면 열차를 눌러 탈 열차를 고르거나 바꿀 수 있고, 다른 구간이면 보기만 한다.
@Composable
fun TrainTrack(state: TripState, legIndex: Int, modifier: Modifier = Modifier, onSelect: (String) -> Unit) {
    val strip = state.strip(legIndex)
    // 다음 갱신이 올 때까지 열차를 조금씩 움직이려고 1초마다 다시 그린다.
    val now by produceState(Instant.now()) {
        while (true) {
            delay(1000)
            value = Instant.now()
        }
    }
    // 칸 너비가 정해진 그림이라 글씨를 한없이 키울 수 없다. 역 이름은 화면 읽기로도 읽힌다.
    val density = LocalDensity.current
    val capped = remember(density) { Density(density.density, density.fontScale.coerceAtMost(1.15f)) }
    CompositionLocalProvider(LocalDensity provides capped) {
        // 구간을 바꾸면 넘겨 본 자리도 처음으로 돌린다.
        key(legIndex) {
            BoxWithConstraints(modifier.fillMaxWidth()) {
                // 역이 몇 개 안 되면 가운데에 놓고, 화면을 넘으면 옆으로 넘겨 본다.
                if (CELL * strip.size <= maxWidth) {
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
                        Diagram(state, legIndex, strip, now, onSelect)
                    }
                } else {
                    val scroll = rememberScrollState()
                    val focus = state.focusIndex(legIndex)
                    val viewport = constraints.maxWidth
                    val first = remember { booleanArrayOf(true) }
                    var browsing by remember(state.trainNo) { mutableStateOf(false) }
                    val dragging by scroll.interactionSource.collectIsDraggedAsState()
                    LaunchedEffect(dragging) {
                        if (dragging && legIndex == state.legIndex && state.train != null) browsing = true
                    }
                    LaunchedEffect(focus, strip.size, viewport, browsing) {
                        if (browsing) return@LaunchedEffect
                        val center = with(capped) { (EDGE + x(focus.toDouble())).roundToPx() }
                        val target = (center - viewport / 2).coerceAtLeast(0)
                        if (first[0]) {
                            first[0] = false
                            scroll.scrollTo(target)
                        } else {
                            scroll.animateScrollTo(target)
                        }
                    }
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Row(Modifier.horizontalScroll(scroll).padding(horizontal = EDGE)) {
                            Diagram(state, legIndex, strip, now, onSelect)
                        }
                        if (browsing) {
                            PillButton("현재 열차로", primary = false, modifier = Modifier.padding(top = 6.dp)) { browsing = false }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Diagram(state: TripState, legIndex: Int, strip: List<Int>, now: Instant, onSelect: (String) -> Unit) {
    val p = LocalPalette.current
    val leg = state.legs[legIndex]
    val line = leg.line
    val color = p.lineColor(line)
    val isCurrent = legIndex == state.legIndex
    val boardAt = strip.indexOf(leg.board).coerceAtLeast(0)
    val destAt = strip.size - 1
    val selected = if (isCurrent) state.train else null
    val viaKey = state.via?.let(SubwayLine::transferKey)

    // 이 그림은 1초마다 다시 그리므로, 그사이 바뀌지 않는 것(올릴 열차, 고를 수 있는 열차, 역마다 붙는 표시)은 상태가 바뀔 때만 다시 가린다.
    val trains = remember(state, legIndex) { state.trains(legIndex) }
    val selectableIds = remember(state, legIndex) {
        if (isCurrent) trains.filter(state::canSelect).mapTo(HashSet()) { it.id } else emptySet()
    }
    val marks = remember(state, legIndex, strip) {
        strip.mapIndexed { position, stationIndex ->
            when {
                position == destAt -> if (legIndex == state.legs.size - 1) "하차" else "환승"
                position == boardAt && !(isCurrent && state.boarded) -> if (legIndex == 0) "승차" else "갈아타기"
                position > boardAt && SubwayLine.transferKey(line.stations[stationIndex]) == viaKey -> "경유"
                else -> null
            }
        }
    }
    val placed = place(state, legIndex, strip, trains, now)
    // 갈아타는 경로에서는 윗줄 자리를 늘 잡아 둔다. 보고 있지 않은 구간의 열차는 받아 두지 않으므로
    // 그 구간이 딱지를 쌓을지 미리 알 수 없고, 자리를 그때그때 잡으면 구간 탭을 바꿀 때 카드 높이가 달라진다.
    val stacked = state.legs.size > 1 || placed.any { it.raised }
    val trackY by animateDpAsState(TRACK_Y + if (stacked) RAISE else 0.dp, label = "track-y")
    val mine = placed.firstOrNull { it.train.id == selected?.id }?.position
    // 색을 칠하는 구간: 고른 열차(없으면 타는 역)부터 내릴 역까지. 나머지는 회색으로 둔다.
    val from by animateFloatAsState(
        (mine ?: boardAt.toDouble()).coerceIn(0.0, destAt.toDouble()).toFloat(),
        tween(1000, easing = LinearEasing), label = "track-from",
    )

    val count = trains.size
    val where = if (!isCurrent) {
        "미리 보기"
    } else {
        state.train?.let { "고른 열차는 ${line.stations[it.stationIndex]} ${it.status.text}" } ?: "열차를 아직 고르지 않음"
    }
    val summary = "${line.name} ${leg.boardName}에서 ${leg.destName}까지 ${leg.stops}정거장. 열차 ${count}대. $where"

    Box(Modifier.size(width = CELL * strip.size, height = trackY + BELOW).semantics { contentDescription = summary }) {
        Box(
            Modifier.offset(x = x(0.0), y = trackY - 2.dp)
                .size(width = CELL * (strip.size - 1).coerceAtLeast(0), height = 4.dp)
                .background(p.hairline, CircleShape),
        )
        Box(
            Modifier.offset(x = x(from.toDouble()), y = trackY - 2.dp)
                .size(width = (x(destAt.toDouble()) - x(from.toDouble())).coerceAtLeast(0.dp), height = 4.dp)
                .background(color, CircleShape),
        )

        Row(verticalAlignment = Alignment.Top) {
            strip.forEachIndexed { position, stationIndex ->
                val name = line.stations[stationIndex]
                val passed = mine?.let { position < it - 0.01 } ?: (position < boardAt)
                Stop(name, color, passed, marks[position], trackY)
            }
        }

        for (item in placed) {
            key(item.train.id) {
                val isMine = item.train.id == selected?.id
                val selection = remember { Animatable(1f) }
                LaunchedEffect(isMine) {
                    if (isMine) {
                        selection.animateTo(1.12f, tween(140))
                        selection.animateTo(1f, tween(180))
                    } else selection.snapTo(1f)
                }
                val selectable = !isMine && item.train.id in selectableIds
                val left by animateDpAsState(x(item.position) - CELL / 2, tween(1000, easing = LinearEasing), label = "train-x")
                val spoken = "${item.train.terminus}행 열차, ${line.stations[item.train.stationIndex]} ${item.train.status.text}" +
                    if (isMine) ", 고른 열차" else ""
                Marker(
                    item.train, line, color, selected = isMine, raised = item.raised, trackY = trackY,
                    modifier = Modifier
                        .offset { IntOffset(left.roundToPx(), 0) }
                        .graphicsLayer { scaleX = selection.value; scaleY = selection.value }
                        .zIndex(if (isMine) 1f else 0f)
                        // 고를 수 없는 열차는 흐리게만 한다.
                        .alpha(if (isMine || selectable || !isCurrent) 1f else 0.4f)
                        .clip(RoundedCornerShape(8.dp))
                        .pressClickable(
                            wash = p.ink, enabled = selectable, feedback = HapticFeedbackType.ContextClick,
                            onClickLabel = "이 열차로 바꿉니다",
                        ) { onSelect(item.train.id) }
                        .clearAndSetSemantics { contentDescription = spoken },
                )
            }
        }
    }
}

// 역 하나: 선 위의 점, 그 아래 이름, 타고 내리는 역이면 그 표시.
@Composable
private fun Stop(name: String, color: Color, passed: Boolean, mark: String?, trackY: Dp) {
    val p = LocalPalette.current
    val emphasized = mark != null
    val faded = if (p.dark) rgb(0x48484A) else rgb(0xC7C7CC)
    val text = if (passed) rgb(0x8E8E93) else p.ink
    Column(
        Modifier.width(CELL).clearAndSetSemantics { contentDescription = mark?.let { "$name, $it" } ?: name },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.padding(top = trackY - 7.dp).height(14.dp), contentAlignment = Alignment.Center) {
            Box(
                Modifier.size(if (emphasized) 14.dp else 9.dp)
                    .background(if (emphasized && !passed) color else p.card, CircleShape)
                    .border(2.5.dp, if (passed) faded else color, CircleShape),
            )
        }
        BasicText(
            name,
            Modifier.padding(top = 8.dp, start = 2.dp, end = 2.dp),
            // 긴 역 이름은 글씨를 줄여 두 줄 안에 넣는다.
            style = textStyle(if (name.length <= 8) TextSize.caption else 10.sp, if (emphasized) FontWeight.SemiBold else FontWeight.Normal, text)
                .copy(textAlign = TextAlign.Center),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (mark != null) {
            BasicText(
                mark,
                Modifier.padding(top = 2.dp),
                style = textStyle(TextSize.caption2, color = text).copy(fontFamily = FontFamily.Monospace, letterSpacing = 0.4.sp),
                maxLines = 1,
            )
        }
    }
}

// 열차 표시: 선 위에 놓인 열차와, 그 위의 행선지 딱지. 딱지를 윗줄로 올렸으면 가는 선으로 잇는다.
@Composable
private fun Marker(train: Train, line: SubwayLine, color: Color, selected: Boolean, raised: Boolean, trackY: Dp, modifier: Modifier) {
    val p = LocalPalette.current
    val gap = if (raised) 5.dp + RAISE else 5.dp
    val tag = RoundedCornerShape(8.dp)
    // 딱지 안의 글씨는 기기의 글씨 크기 설정을 따르지 않는다. 칸에 꼭 맞춘 크기라서다.
    val density = LocalDensity.current
    val small = with(density) { 11.dp.toSp() }
    val tiny = with(density) { 9.dp.toSp() }
    // 열차 동그라미의 가운데가 선에 오도록 맞춘다.
    Column(modifier.width(CELL).padding(top = (trackY - 14.dp - gap - 30.dp).coerceAtLeast(0.dp)), horizontalAlignment = Alignment.CenterHorizontally) {
        Column(
            Modifier.size(width = CELL - 6.dp, height = 30.dp)
                .background(if (selected) p.card else p.surfaceSoft, tag)
                .then(if (selected) Modifier.border(1.5.dp, color, tag) else Modifier)
                .padding(horizontal = 4.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            BasicText(
                "${train.terminus}행",
                style = textStyle(small, FontWeight.Medium, p.ink).copy(lineHeight = small * 1.15f),
                maxLines = 1,
                overflow = TextOverflow.Clip,
            )
            BasicText(
                if (train.isExpress) (if (train.isLimited) "특급" else "급행") else train.id,
                style = textStyle(tiny, if (train.isExpress) FontWeight.Bold else FontWeight.Normal, if (train.isExpress) p.accent else p.ink)
                    .copy(fontFamily = FontFamily.Monospace, lineHeight = tiny * 1.15f),
                maxLines = 1,
                overflow = TextOverflow.Clip,
            )
        }
        Box(Modifier.size(width = 1.5.dp, height = gap).background(if (raised) (if (p.dark) rgb(0x48484A) else rgb(0xC7C7CC)) else Color.Transparent))
        Box(
            Modifier.size(28.dp)
                .background(if (selected) color else p.card, CircleShape)
                .border(2.dp, if (selected) p.card else color, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                Icons.Train, contentDescription = null,
                tint = if (selected) (if (line.darkTextOnBadge) Color.Black else Color.White) else color,
                modifier = Modifier.size(15.dp),
            )
        }
    }
}
