package io.github.superrookiee.station.ui

import androidx.compose.foundation.layout.height
import androidx.compose.foundation.background
import androidx.compose.animation.core.animate
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.SideEffect
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import kotlinx.coroutines.launch
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.snap
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.graphics.Color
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

// 높이와 이동, 투명도가 함께 멈추도록 한 곡선을 쓴다.
private val openEasing = CubicBezierEasing(0.22f, 0.32f, 0.24f, 1f)
private val closeEasing = CubicBezierEasing(0.28f, 0.06f, 0.32f, 1f)
private val openStack = tween<Float>(480, easing = openEasing)
private val closeStack = tween<Float>(640, easing = closeEasing)

// 끝에서 당길 때는 표시를 고정하고, 두 장 사이에서는 강조할 길이를 나누어 전체 폭을 유지한다.
internal fun pageWeight(index: Int, selected: Int, count: Int, offset: Float): Float {
    val position = (selected + offset).coerceIn(0f, (count - 1).toFloat())
    return (1f - kotlin.math.abs(index - position)).coerceAtLeast(0f)
}

// 놓는 속도를 이어받되 반대로 끌거나 끝에 가까울 때도 목적지를 지나치지 않게 한다.
internal fun pageControlY(distance: Float, velocity: Float, durationMs: Int): Float =
    if (distance == 0f) 0f else (0.24f * durationMs / 1000f * velocity / distance).coerceIn(0f, 0.95f)

// 겹쳐 둔 장이 내미는 높이를 아직 재지 못했을 때 쓰는 어림값
private val ROUGH_PEEK = 124.dp

// 승차권이 출발역의 큰 이름이 그려진 자리를 알리는 길. 겹쳐 둔 묶음이 장을 어디까지 내밀지 정하는 데 쓴다.
// 테마마다 글꼴이 달라 이 높이가 달라지므로, 정해 둔 값 대신 그린 자리를 잰다.
val LocalTicketPeek = compositionLocalOf<((LayoutCoordinates) -> Unit)?> { null }

// 지갑 속 카드처럼 겹쳐 둔 승차권 묶음.
// 평소에는 장마다 출발역과 도착역이 적힌 윗부분만 내밀고 맨 앞 장만 다 보인다.
// 한 장을 누르면 그 장만 남아 맨 위로 올라오고 나머지는 사라진다. 그 아래에 무엇을 보일지는 부르는 쪽이 정한다.
// 옆으로 넘기는 방식과 달리 넣어 둔 경로가 한눈에 다 보이고, 고른 뒤에는 그 한 장에만 눈이 간다.
// 꺼낸 뒤에는 옆으로 밀어 이웃한 장으로 넘어갈 수 있어서, 다른 경로를 보려고 다시 겹쳤다 꺼내지 않아도 된다.
@Composable
fun TicketStack(
    // 뒤에서 앞 순서. 마지막이 맨 앞 장이다.
    routes: List<FavoriteRoute>,
    // 꺼낸 장. null이면 모두 겹쳐 둔 상태다.
    pulled: String?,
    onPull: (String?) -> Unit,
    modifier: Modifier = Modifier,
    // 길게 눌러 둔 장. 겹친 순서는 그대로 두고 이 장만 앞으로 내어, 무엇을 고치거나 빼려는지 다 보이게 한다.
    held: String? = null,
    // 장 하나를 그린다. `onClick`은 장을 눌렀을 때 할 일이고 `clickLabel`은 그 설명이다.
    card: @Composable (route: FavoriteRoute, onClick: () -> Unit, clickLabel: String) -> Unit,
) {
    val p = LocalPalette.current
    val density = LocalDensity.current
    // 장마다 잰, 큰 역 이름이 끝나는 높이
    val nameEnds = remember { mutableStateMapOf<String, Float>() }
    // 겹쳐 둔 장은 노선 줄과 큰 역 이름까지만 내민다. 장마다 어긋나지 않게 가장 큰 값 하나로 맞춘다.
    val restingScale = 0.98f
    val nameEnd = routes.mapNotNull { nameEnds[it.id] }.maxOrNull() ?: with(density) { (ROUGH_PEEK * fontScale).toPx() }
    val peek = nameEnd * restingScale + with(density) { 4.dp.toPx() }
    // 장마다 잰 높이. 역 이름이 길어 위아래로 쌓인 장은 더 높다.
    val heights = remember { mutableStateMapOf<String, Int>() }
    fun heightOf(id: String?): Float = heights[id]?.toFloat() ?: with(density) { 190.dp.toPx() }

    // 꺼낸 경로가 그사이 지워졌으면 겹쳐 둔 상태로 본다.
    val selected = routes.indexOfFirst { it.id == pulled }
    val active = routes.getOrNull(selected)?.id
    // 꺼낸 동안에는 가장 높은 장에 맞춰 둔다. 장마다 높이를 따라가면 옆으로 넘길 때 그 아래가 위아래로 출렁인다.
    val total = if (active == null) (routes.size - 1) * peek + heightOf(routes.lastOrNull()?.id) else routes.maxOf { heightOf(it.id) }
    // 높이를 재기 전의 어림값에서 움직여 들어오지 않게, 다 잰 뒤부터 움직인다.
    val measured = routes.all { it.id in heights }

    // 겹치고 꺼낼 때만 세로 위치를 움직인다. 옆 장으로 바뀌는 순간에는 두 장 모두 같은 높이에 있어야 한다.
    var lastSelected by remember { mutableStateOf(selected) }
    SideEffect { if (selected >= 0) lastSelected = selected }
    val focus = if (selected >= 0) selected else lastSelected
    val stackMotion = if (active != null) openStack else closeStack
    val expanded by animateFloatAsState(if (active != null) 1f else 0f, stackMotion, label = "stack-open")
    val animatedTotal by animateFloatAsState(total, if (measured) stackMotion else snap(), label = "stack-height")
    var stackWidth by remember { mutableStateOf(0) }
    val stride = stackWidth + with(density) { 24.dp.toPx() }
    var dragX by remember(active) { mutableFloatStateOf(0f) }
    var paging by remember(active) { mutableStateOf(false) }
    var settling by remember(active) { mutableStateOf(false) }
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val latestRoutes by rememberUpdatedState(routes)
    val latestActive by rememberUpdatedState(active)

    // 손가락을 따라가는 동안 두 장의 간격을 고정하고 놓을 때만 움직임을 이어 간다.
    fun page(step: Int, velocity: Float = 0f) {
        if (settling || active == null || stackWidth == 0) return
        val target = latestRoutes.getOrNull(selected + step)?.takeIf { step != 0 }
        if (step != 0) {
            haptics.performHapticFeedback(if (target != null) HapticFeedbackType.ContextClick else HapticFeedbackType.TextHandleMove)
        }
        paging = true
        settling = true
        scope.launch {
            val end = if (target == null) 0f else -step * stride
            val duration = if (target == null) 280 else 400
            val y = pageControlY(end - dragX, velocity, duration)
            val motion = tween<Float>(duration, easing = CubicBezierEasing(0.24f, y, 0.32f, 1f))
            animate(dragX, end, animationSpec = motion) { value, _ -> dragX = value }
            if (target != null && latestActive == active && latestRoutes.any { it.id == target.id }) {
                // 새 장에 맞춘 상태는 다음 배치에서 함께 초기화해 이전 장이 한 프레임 되돌아오지 않게 한다.
                onPull(target.id)
            } else {
                dragX = 0f
                paging = false
                settling = false
            }
        }
    }

    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
    Layout(
        content = {
            routes.forEachIndexed { index, route ->
                key(route.id) {
                    val lifted = index == selected
                    val shown = active == null || lifted
                    val beside = paging && kotlin.math.abs(index - selected) == 1
                    val rest = index * peek
                    val destination = when {
                        index == focus -> 0f
                        index > focus -> rest + with(density) { 180.dp.toPx() }
                        else -> rest
                    }
                    val openScale = if (index == focus) 1f else if (index < focus) 0.94f else restingScale
                    // 길게 누른 장은 조금 키워 묶음에서 떠오른 것으로 보인다.
                    val raised = active == null && route.id == held
                    val lift by animateFloatAsState(
                        if (raised) 1f else 0f,
                        if (raised) tween(160) else tween(150, easing = CubicBezierEasing(0.18f, 0.82f, 0.32f, 1f)),
                        label = "stack-lift",
                    )
                    val edge by animateFloatAsState(if (index > 0 && active == null) 1f else 0f, stackMotion, label = "stack-edge")
                    val radius = p.radiusLarge
                    // 장과 그 안의 역 이름이 놓인 자리. 둘을 다 알아야 이름이 장의 어디에서 끝나는지 잴 수 있다.
                    val placed = remember { arrayOfNulls<LayoutCoordinates>(2) }
                    fun measureName() {
                        val box = placed[0]?.takeIf { it.isAttached } ?: return
                        val name = placed[1]?.takeIf { it.isAttached } ?: return
                        // 확대 중 좌표 변환에서 생기는 한 화소 미만의 오차로 다시 배치하지 않는다.
                        val end = box.localPositionOf(name, Offset(0f, name.size.height.toFloat())).y
                        if (end > 0f && kotlin.math.abs((nameEnds[route.id] ?: 0f) - end) >= 1f) nameEnds[route.id] = end
                    }
                    Box(
                        Modifier
                            .zIndex(if (raised || lift > 0f) routes.size.toFloat() else index.toFloat())
                            // 맨 앞으로 나온 장을 바로 뒤로 보내면 아랫부분이 끊기므로, 다음 장에 덮일 만큼만 서서히 걷는다.
                            .drawWithContent {
                                if (!raised && lift > 0f && index < routes.lastIndex) {
                                    val margin = 16.dp.toPx()
                                    val bottom = peek + (size.height + margin - peek) * lift
                                    clipRect(-margin, -margin, size.width + margin, bottom) {
                                        this@drawWithContent.drawContent()
                                    }
                                } else {
                                    drawContent()
                                }
                            }
                            .onSizeChanged { heights[route.id] = it.height }
                            // 꺼낸 장을 옆으로 끌어 이웃한 장으로 넘긴다. 위아래로 미는 것은 목록이 그대로 받는다.
                            // 장을 옮기는 것보다 바깥에서 받아야 한다. 안쪽에서 받으면 장이 손가락을 따라 움직인 만큼이 끈 거리에서 도로 빠진다.
                            .then(
                                if (lifted && routes.size > 1) {
                                    Modifier
                                        .pointerInput(active, stackWidth, routes.size) {
                                            val tracker = VelocityTracker()
                                            var pulled = 0f
                                            detectHorizontalDragGestures(
                                                onDragStart = {
                                                    tracker.resetTracking()
                                                    pulled = 0f
                                                    if (!settling) paging = true
                                                },
                                                onDragCancel = { if (paging) page(0) },
                                                onDragEnd = {
                                                    // 반쯤 끌었거나 빠르게 튕겼으면 넘긴다.
                                                    val speed = tracker.calculateVelocity().x
                                                    val far = size.width * 0.3f
                                                    val fast = 500.dp.toPx()
                                                    val step = if (dragX < -far || speed < -fast) 1 else if (dragX > far || speed > fast) -1 else 0
                                                    val resisted = if (pulled < 0) selected == latestRoutes.lastIndex else selected == 0
                                                    page(step, if (resisted) speed * 0.16f else speed)
                                                },
                                            ) { change, amount ->
                                                pulled += amount
                                                tracker.addPosition(change.uptimeMillis, Offset(pulled, 0f))
                                                if (!settling) {
                                                    val open = if (pulled < 0) selected < latestRoutes.lastIndex else selected > 0
                                                    dragX = if (open) pulled.coerceIn(-stride, stride) else pulled * 0.16f
                                                }
                                            }
                                        }
                                        .semantics(mergeDescendants = true) {
                                            customActions = listOfNotNull(
                                                if (index < routes.size - 1) CustomAccessibilityAction("다음 승차권") { page(1); true } else null,
                                                if (index > 0) CustomAccessibilityAction("이전 승차권") { page(-1); true } else null,
                                            )
                                        }
                                } else Modifier,
                            )
                            .graphicsLayer {
                                // 투명해진 뒤에는 상세의 버튼을 가로채지 않도록 터치 영역도 옮긴다.
                                val visibility = if (index == focus || beside) 1f else 1f - expanded
                                val scale = if (beside) 1f else restingScale + (openScale - restingScale) * expanded
                                translationX = when {
                                    visibility == 0f -> size.width * 2
                                    lifted || beside -> (index - selected) * stride + dragX
                                    else -> 0f
                                }
                                translationY = if (beside) 0f else rest + (destination - rest) * expanded
                                alpha = visibility
                                transformOrigin = TransformOrigin(0.5f, 0f)
                                scaleX = scale * (1f + 0.03f * lift)
                                scaleY = scale * (1f + 0.03f * lift)
                            }
                            // 사라진 장은 화면 읽기에도 잡히지 않게 한다.
                            .then(if (shown) Modifier else Modifier.clearAndSetSemantics {})
                            // 승차권이 모두 같은 색이라, 뒤 장 위로 그림자를 드리워 장과 장의 경계를 가른다.
                            // 위쪽으로 지는 그림자는 따로 없어서, 옅은 판을 조금씩 올려 겹쳐 그려 흐린 그림자를 만든다.
                            .drawBehind {
                                val corner = CornerRadius(radius.toPx())
                                // 떠오른 장 아래에는 짙은 그림자를 깐다.
                                if (lift > 0f) {
                                    for (step in 1..10) {
                                        drawRoundRect(Color.Black.copy(alpha = 0.035f * lift), Offset(0f, step.dp.toPx() * 1.4f), size, corner)
                                    }
                                }
                                if (edge == 0f) return@drawBehind
                                val band = Size(size.width, minOf(size.height, 48.dp.toPx()))
                                for (step in 1..8) {
                                    drawRoundRect(Color.Black.copy(alpha = 0.03f * edge), Offset(0f, -step.dp.toPx()), band, corner)
                                }
                            }
                            // 장을 옮기는 것보다 안쪽에서 자리를 받아야, 옮긴 거리가 이름의 높이에 섞이지 않는다.
                            .onGloballyPositioned { placed[0] = it; measureName() },
                    ) {
                        CompositionLocalProvider(LocalTicketPeek provides { placed[1] = it; measureName() }) {
                            card(
                                route,
                                {
                                    // 출발하면서 자동으로 접히는 경우에는 출발 버튼의 진동만 남긴다.
                                    if (shown && !paging) {
                                        val closing = route.id == active
                                        haptics.performHapticFeedback(if (closing) HapticFeedbackType.TextHandleMove else HapticFeedbackType.ContextClick)
                                        onPull(if (closing) null else route.id)
                                    }
                                },
                                if (route.id == active) "다른 승차권과 다시 겹쳐 두기" else "이 승차권을 꺼내 자세히 보기",
                            )
                        }
                    }
                }
            }
        },
        modifier = Modifier.zIndex(1f).onSizeChanged { stackWidth = it.width },
    ) { measurables, constraints ->
        // 사라진 장도 제 높이대로 재야 하므로 높이를 묶지 않는다.
        val placeables = measurables.map { it.measure(constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity)) }
        layout(constraints.maxWidth, animatedTotal.roundToInt()) {
            placeables.forEach { it.place(0, 0) }
        }
    }

    // 꺼낸 장 아래에 두는 점. 옆으로 넘길 장이 있다는 것과 지금 어디쯤인지를 알린다.
    // 어느 승차권인지는 헤더의 이름이 알리므로 숫자는 적지 않는다.
    AnimatedVisibility(
        active != null && routes.size > 1,
        enter = fadeIn(tween(240, 140)) + expandVertically(tween(480, easing = openEasing)),
        exit = fadeOut(tween(160)) + shrinkVertically(tween(640, easing = closeEasing)),
    ) {
        val ink = LocalPalette.current.ink
        if (routes.isEmpty()) return@AnimatedVisibility
        val current = focus.coerceIn(routes.indices)
        val offset = if (active == null) 0f else -dragX / stride
        Row(
            Modifier.padding(top = 12.dp).height(20.dp).clearAndSetSemantics { contentDescription = "승차권 ${routes.size}장 가운데 ${current + 1}번째" },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            routes.indices.forEach { index ->
                val weight = pageWeight(index, current, routes.size, offset)
                Box(Modifier.size((6 + 12 * weight).dp, 6.dp).clip(CircleShape).background(ink.copy(alpha = 0.28f + 0.72f * weight)))
            }
        }
    }
    }
}
