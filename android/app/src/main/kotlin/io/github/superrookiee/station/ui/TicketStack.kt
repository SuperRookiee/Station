package io.github.superrookiee.station.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import io.github.superrookiee.station.model.FavoriteRoute
import kotlin.math.roundToInt

// 겹쳐 둔 장이 내미는 높이를 아직 재지 못했을 때 쓰는 어림값
private val ROUGH_PEEK = 112.dp

// 승차권이 출발역의 큰 이름이 그려진 자리를 알리는 길. 겹쳐 둔 묶음이 장을 어디까지 내밀지 정하는 데 쓴다.
// 테마마다 글꼴이 달라 이 높이가 달라지므로, 정해 둔 값 대신 그린 자리를 잰다.
val LocalTicketPeek = compositionLocalOf<((LayoutCoordinates) -> Unit)?> { null }
// 아래로 내려간 묶음에서 장마다 어긋나는 높이
private val PILE_STEP = 12.dp
// 묶음의 맨 앞 장이 보이는 높이
private val PILE_SHOWN = 40.dp
// 펼친 장과 묶음 사이
private val GAP = 14.dp

// 지갑 속 카드처럼 겹쳐 둔 승차권 묶음.
// 평소에는 장마다 출발역과 도착역이 적힌 윗부분만 내밀고 맨 앞 장만 다 보인다.
// 한 장을 누르면 그 장이 맨 위로 올라와 펼쳐지고, 나머지는 아래로 내려가 한 묶음이 된다.
// 옆으로 넘기는 방식과 달리 넣어 둔 경로가 한눈에 다 보이고, 고른 뒤에는 그 한 장에만 눈이 간다.
@Composable
fun TicketStack(
    // 뒤에서 앞 순서. 마지막이 맨 앞 장이다.
    routes: List<FavoriteRoute>,
    // 꺼내 펼친 장. null이면 모두 겹쳐 둔 상태다.
    pulled: String?,
    onPull: (String?) -> Unit,
    modifier: Modifier = Modifier,
    // 장 하나를 그린다. `full`은 다 보여서 안의 버튼을 누를 수 있는 장인지, `onClick`은 장을 눌렀을 때 할 일과 그 설명이다.
    card: @Composable (route: FavoriteRoute, full: Boolean, onClick: (() -> Unit)?, clickLabel: String?) -> Unit,
) {
    val p = LocalPalette.current
    val density = LocalDensity.current
    // 장마다 잰, 큰 역 이름이 끝나는 높이
    val nameEnds = remember { mutableStateMapOf<String, Float>() }
    // 겹쳐 둔 장은 노선 줄과 큰 역 이름까지만 내민다. 장마다 어긋나지 않게 가장 큰 값 하나로 맞춘다.
    val peek = routes.mapNotNull { nameEnds[it.id] }.maxOrNull()?.let { it + with(density) { 1.dp.toPx() } }
        ?: with(density) { (ROUGH_PEEK * fontScale).toPx() }
    val pileStep = with(density) { PILE_STEP.toPx() }
    val pileShown = with(density) { PILE_SHOWN.toPx() }
    val gap = with(density) { GAP.toPx() }
    // 장마다 잰 높이. 역 이름이 길어 위아래로 쌓인 장은 더 높다.
    val heights = remember { mutableStateMapOf<String, Int>() }
    fun heightOf(id: String?): Float = heights[id]?.toFloat() ?: with(density) { 270.dp.toPx() }

    // 꺼낸 경로가 그사이 지워졌으면 겹쳐 둔 상태로 본다.
    val active = if (routes.size > 1) routes.firstOrNull { it.id == pulled }?.id else null
    val rest = routes.filter { it.id != active }
    val activeHeight = heightOf(active)
    val total = if (active == null) (routes.size - 1) * peek + heightOf(routes.lastOrNull()?.id)
    else activeHeight + gap + (rest.size - 1) * pileStep + pileShown
    // 높이를 재기 전의 어림값에서 움직여 들어오지 않게, 다 잰 뒤부터 움직인다.
    val measured = routes.all { it.id in heights }
    val animatedTotal by animateFloatAsState(total, if (measured) spring(0.82f, 320f) else snap(), label = "stack-height")

    // 장을 꺼내고 넣는 것을 손끝으로도 알 수 있게 가장 약한 진동을 쓴다.
    val haptics = LocalHapticFeedback.current
    var settled by remember { mutableStateOf(active) }
    LaunchedEffect(active) {
        if (active != settled) {
            settled = active
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        }
    }

    Layout(
        content = {
            routes.forEachIndexed { index, route ->
                key(route.id) {
                    val piled = active != null && route.id != active
                    val order = rest.indexOfFirst { it.id == route.id }.coerceAtLeast(0)
                    val full = if (active == null) index == routes.lastIndex else !piled
                    val targetY = when {
                        active == null -> index * peek
                        piled -> activeHeight + gap + order * pileStep
                        else -> 0f
                    }
                    // 묶음은 뒤로 갈수록 작게 해서 여러 장이 포개진 것으로 보이게 한다.
                    val targetScale = if (piled) maxOf(0.8f, 1f - 0.04f * (rest.size - order)) else 1f
                    // 한꺼번에 움직이지 않고 차례로 따라가게, 뒤따르는 장일수록 조금 무르게 당긴다.
                    val stiffness = if (route.id == active) 320f else (320f - order * 40f).coerceAtLeast(180f)
                    val y by animateFloatAsState(targetY, if (measured) spring(0.82f, stiffness) else snap(), label = "stack-y")
                    val scale by animateFloatAsState(targetScale, spring(0.82f, stiffness), label = "stack-scale")
                    val radius = p.radiusLarge
                    // 장과 그 안의 역 이름이 놓인 자리. 둘을 다 알아야 이름이 장의 어디에서 끝나는지 잴 수 있다.
                    val placed = remember { arrayOfNulls<LayoutCoordinates>(2) }
                    fun measureName() {
                        val box = placed[0]?.takeIf { it.isAttached } ?: return
                        val name = placed[1]?.takeIf { it.isAttached } ?: return
                        nameEnds[route.id] = box.localPositionOf(name, Offset(0f, name.size.height.toFloat())).y
                    }
                    Box(
                        Modifier
                            .zIndex(index.toFloat())
                            .onSizeChanged { heights[route.id] = it.height }
                            .graphicsLayer {
                                translationY = y
                                scaleX = scale
                                scaleY = scale
                                transformOrigin = TransformOrigin(0.5f, 0f)
                            }
                            // 승차권이 모두 같은 색이라, 뒤 장 위로 그림자를 드리워 장과 장의 경계를 가른다.
                            // 위쪽으로 지는 그림자는 따로 없어서, 옅은 판을 조금씩 올려 겹쳐 그려 흐린 그림자를 만든다.
                            .drawBehind {
                                if (index == 0) return@drawBehind
                                val corner = CornerRadius(radius.toPx())
                                val band = Size(size.width, minOf(size.height, 48.dp.toPx()))
                                for (step in 1..8) {
                                    drawRoundRect(Color.Black.copy(alpha = 0.03f), Offset(0f, -step.dp.toPx()), band, corner)
                                }
                            }
                            // 장을 옮기고 줄이는 것보다 안쪽에서 자리를 받아야, 옮긴 거리가 이름의 높이에 섞이지 않는다.
                            .onGloballyPositioned { placed[0] = it; measureName() },
                    ) {
                        val toggle = { onPull(if (piled || route.id == active) null else route.id) }
                        CompositionLocalProvider(LocalTicketPeek provides { placed[1] = it; measureName() }) {
                            card(
                                route, full,
                                if (routes.size > 1) toggle else null,
                                if (piled) "승차권을 모두 다시 펼쳐 놓기" else if (route.id == active) "다른 승차권과 다시 겹쳐 두기" else "이 승차권을 꺼내 펼치기",
                            )
                        }
                    }
                }
            }
        },
        // 묶음은 윗부분만 보이게 아래를 자른다. 그림자가 잘리지 않게 나머지 쪽은 넉넉히 둔다.
        modifier = modifier.drawWithContent {
            val room = 40.dp.toPx()
            clipRect(-room, -room, size.width + room, size.height + if (active == null) 8.dp.toPx() else 0f) {
                this@drawWithContent.drawContent()
            }
        },
    ) { measurables, constraints ->
        // 묶음에 들어간 장도 제 높이대로 재야 하므로 높이를 묶지 않는다.
        val placeables = measurables.map { it.measure(constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity)) }
        layout(constraints.maxWidth, animatedTotal.roundToInt()) {
            placeables.forEach { it.place(0, 0) }
        }
    }
}
