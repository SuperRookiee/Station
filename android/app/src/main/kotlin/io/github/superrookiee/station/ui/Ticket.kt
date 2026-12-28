package io.github.superrookiee.station.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.layout.Layout
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.ViewConfiguration
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.model.Barcode
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.RouteOption
import java.time.ZonedDateTime

// 화면에 적는 소요 시간(분). 1분보다 짧게 적지 않는다.
val RouteOption.minutes: Int get() = maxOf(1, Math.round(seconds / 60).toInt())
val RouteOption.transferText: String get() = (legs.size - 1).let { if (it == 0) "환승 없음" else "환승 ${it}회" }

// 지나는 역의 수 (내리는 역까지)
val RouteOption.stops: Int get() = legs.sumOf { it.stops }

// 갈아타는 역의 이름들. 갈아타지 않으면 "없음".
val RouteOption.transferStations: String get() = if (legs.size > 1) legs.dropLast(1).joinToString("·") { it.destName } else "없음"

// "오전 8:34"
private fun clock(time: ZonedDateTime): String {
    val shown = if (time.hour % 12 == 0) 12 else time.hour % 12
    return "${if (time.hour < 12) "오전" else "오후"} $shown:${time.minute.toString().padStart(2, '0')}"
}

// 점선 양 끝을 파낸 반원의 반지름
private val NOTCH = 9.dp

// 승차권 모양의 색 판. 점선 위쪽(`top`)과 떼어 내는 쪽(`stub`)으로 나뉘고, 점선 양 끝은 반원으로 파여 있다.
// 홈의 즐겨찾기와 안내 화면의 맨 위 카드가 같은 모양을 쓴다.
@Composable
fun TicketCard(
    modifier: Modifier = Modifier,
    color: Color = LocalPalette.current.blockRoute,
    // 둘레에 두르는 색. 타는 노선의 색을 탄 순서대로 넣으면 왼쪽(출발)에서 오른쪽(도착)으로 이어진다. 비면 두르지 않는다.
    border: List<Color> = emptyList(),
    top: @Composable () -> Unit,
    stub: @Composable () -> Unit,
) {
    val p = LocalPalette.current
    val density = LocalDensity.current
    // 떼어 내는 쪽의 높이. 이것을 알아야 홈을 점선 자리에 팔 수 있다.
    var stubHeight by remember { mutableIntStateOf(0) }
    val shape = remember(stubHeight, p.radiusLarge, density) {
        with(density) { TicketShape(p.radiusLarge.toPx(), NOTCH.toPx(), stubHeight.toFloat()) }
    }
    Column(
        modifier
            .fillMaxWidth()
            .shadow(if (p.dark) 0.dp else 3.dp, shape, clip = false, ambientColor = Color.Black.copy(alpha = 0.5f), spotColor = Color.Black.copy(alpha = 0.35f))
            .clip(shape)
            .background(color)
            .then(
                when {
                    // 승차권이 모두 같은 색이라 겹쳐 두면 가려내기 어려우므로, 타는 노선의 색을 둘레에 가늘게 두른다.
                    // 양 끝 모서리에서는 섞이지 않은 제 색이 보이게 안쪽으로 조금 들여 놓는다.
                    border.size > 1 -> Modifier.border(
                        2.5.dp,
                        Brush.horizontalGradient(*border.mapIndexed { i, c -> (0.15f + 0.7f * i / (border.size - 1)) to c }.toTypedArray()),
                        shape,
                    )
                    border.size == 1 -> Modifier.border(2.5.dp, border[0], shape)
                    // 색 판이 화면 모드를 따르는 테마는 어두운 화면에서 바탕과 붙어 보이므로 가는 선을 두른다.
                    p.blocksFollowScheme && p.dark -> Modifier.border(1.dp, p.hairline, shape)
                    else -> Modifier
                },
            ),
    ) {
        Box(Modifier.fillMaxWidth().padding(start = CardMetrics.padding, end = CardMetrics.padding, top = 18.dp, bottom = 20.dp)) { top() }
        // 떼어 내는 자리의 점선. 자리를 차지하지 않고 두 쪽의 경계 위에 긋는다.
        Box(
            Modifier.fillMaxWidth().height(0.dp).padding(horizontal = NOTCH + 6.dp).drawBehind {
                drawLine(
                    p.onBlock.copy(alpha = 0.55f), Offset(0f, 0f), Offset(size.width, 0f), strokeWidth = 1.5.dp.toPx(), cap = StrokeCap.Round,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 6.dp.toPx())),
                )
            },
        )
        Box(
            Modifier.fillMaxWidth().onSizeChanged { stubHeight = it.height }.padding(horizontal = CardMetrics.padding, vertical = 16.dp),
        ) { stub() }
    }
}

// 승차권의 가운데 줄. 항공권의 문법을 빌려, 출발과 도착을 양 끝에 같은 크기로 적고
// 그 사이의 선로 위아래에 소요 시간과 환승을, 역 이름 아래에는 떠나는 때와 닿는 때를 적는다.
@Composable
fun TicketEndpoints(
    from: String,
    to: String,
    // 역 이름 아래에 적는 글 (시각 등)
    fromNote: String? = null,
    toNote: String? = null,
    // 선로 위아래에 적는 글 (소요 시간과 환승)
    above: String? = null,
    below: String? = null,
    summaryOnly: Boolean = false,
) {
    // 보조 글이 사라져도 역 이름과 열차가 움직이지 않도록 자리를 남긴다.
    val detail = Modifier.alpha(if (summaryOnly) 0f else 1f)
    val p = LocalPalette.current
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val measurer = rememberTextMeasurer()
        val style = textStyle(TextSize.title, p.displayWeight, p.onBlock)
        val note = textStyle(TextSize.subheadline, FontWeight.Medium, p.onBlock)
        fun width(name: String, time: String?) = maxOf(measurer.measure(name, style).size.width, time?.let { measurer.measure(it, note).size.width } ?: 0)
        val fromWidth = with(density) { width(from, fromNote).toDp() }
        val toWidth = with(density) { width(to, toNote).toDp() }
        // 열차가 가운데에 오려면 긴 쪽 역이 절반 안에 들어야 하고, 위아래 글은 두 역 사이에 들어야 한다.
        val fits = fromWidth + toWidth + 72.dp + 24.dp <= maxWidth && (maxOf(fromWidth, toWidth) + 30.dp) * 2 + 16.dp <= maxWidth
        if (fits) {
            // 열차는 두 역 이름 사이가 아니라 카드의 가운데에 둔다. 그래야 이름 길이가 다른 승차권을 겹치거나 넘겨도 열차가 같은 자리에 있다.
            Layout(
                content = {
                    Endpoint("출발", from, fromNote, Alignment.Start, detail)
                    Endpoint("도착", to, toNote, Alignment.End, detail)
                    Icon(Icons.Train, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(16.dp))
                    Dots()
                    Dots()
                    Box(detail) { if (above != null) Eyebrow(above, color = p.onBlock) }
                    Box(detail) { if (below != null) Eyebrow(below, color = p.onBlock) }
                },
                modifier = Modifier.fillMaxWidth(),
            ) { measurables, constraints ->
                val loose = constraints.copy(minWidth = 0, minHeight = 0)
                val start = measurables[0].measure(loose)
                val end = measurables[1].measure(loose)
                val train = measurables[2].measure(loose)
                val top = measurables[5].measure(loose)
                val bottom = measurables[6].measure(loose)
                val width = constraints.maxWidth
                val gap = 12.dp.roundToPx()
                val inner = 6.dp.roundToPx()
                val spacing = 6.dp.roundToPx()
                // 점선은 역에서 열차까지 잇는다. 양쪽 길이는 역 이름에 따라 달라진다.
                val left = (width - train.width) / 2 - inner
                val right = (width + train.width) / 2 + inner
                val leftDots = measurables[3].measure(Constraints.fixed((left - start.width - gap).coerceAtLeast(0), 2.dp.roundToPx()))
                val rightDots = measurables[4].measure(Constraints.fixed((width - end.width - gap - right).coerceAtLeast(0), 2.dp.roundToPx()))
                val above = if (top.height > 0) top.height + spacing else 0
                val column = above + train.height + if (bottom.height > 0) spacing + bottom.height else 0
                val height = maxOf(start.height, end.height, column)
                layout(width, height) {
                    start.place(0, (height - start.height) / 2)
                    end.place(width - end.width, (height - end.height) / 2)
                    val y = (height - column) / 2
                    val line = y + above + train.height / 2
                    top.place((width - top.width) / 2, y)
                    train.place((width - train.width) / 2, y + above)
                    bottom.place((width - bottom.width) / 2, y + column - bottom.height)
                    leftDots.place(left - leftDots.width, line - leftDots.height / 2)
                    rightDots.place(right, line - rightDots.height / 2)
                }
            }
        } else {
            // 역 이름이 길거나 글씨를 키워 나란히 놓을 수 없으면 위아래로 쌓는다.
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Endpoint("출발", from, fromNote, Alignment.Start, detail)
                if (above != null || below != null) Box(detail) { Eyebrow(listOfNotNull(above, below).joinToString(" · "), color = p.onBlock) }
                Endpoint("도착", to, toNote, Alignment.Start, detail)
            }
        }
    }
}

// 홈의 승차권: 즐겨찾기 경로 하나. 이 화면의 색 판이다.
// 항공권처럼 위쪽에는 출발과 도착을 크게 적고, 점선 아래의 떼어 내는 쪽에는 정차역 수와 환승역, 바코드를 둔다.
// 겹쳐 두는 카드라 버튼을 올리지 않는다. 누르면 이 한 장만 남고, 출발 버튼과 자세한 내용은 그 아래에 나온다.
// 시각은 역 사이 운행 시간으로 어림한 것이라 조회 횟수를 쓰지 않는다. 길게 누르면 고치거나 뺄 수 있다.
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun Ticket(
    route: FavoriteRoute,
    // 이 경로로 떠나면 고르게 될 경로. 찾지 못했으면 null.
    option: RouteOption?,
    now: ZonedDateTime,
    modifier: Modifier = Modifier,
    // 홈 헤더에 적힌 지금 출발역에서 떠나는 경로인지. 그러면 딱지를 붙여, 헤더의 역과 승차권의 역이 같은 곳임을 알린다.
    here: Boolean = false,
    summaryOnly: Boolean = false,
    // 장을 눌렀을 때 할 일과 그 설명. 겹쳐 둔 묶음에서 장을 꺼내고 넣는 데 쓴다.
    onClick: (() -> Unit)? = null,
    onClickLabel: String? = null,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    // 길게 눌러 메뉴가 떴는지 알린다. 묶음이 이 장을 앞으로 내는 데 쓴다.
    menu: Boolean,
    onHeld: (Boolean) -> Unit,
    expanded: Boolean = false,
) {
    val p = LocalPalette.current
    // 길게 누르는 시간을 시스템 기본값보다 줄여, 누르자마자 장이 떠오르고 메뉴가 나오게 한다.
    val touch = LocalViewConfiguration.current
    val quick = remember(touch, expanded) {
        object : ViewConfiguration by touch {
            override val longPressTimeoutMillis: Long get() = if (expanded) 200 else 160
        }
    }
    // 지금 떠나면 닿는 시각. 열차를 기다리는 시간이 빠진 어림이지만, 소요 시간에 이미 "약"이 붙어 있어 여기에는 덧붙이지 않는다.
    val arrival = option?.let { clock(now.plusSeconds(it.seconds.toLong())) }
    val spoken = if (option != null) {
        (if (here) "여기서 출발, " else "") + "${route.from}에서 ${route.to}, 약 ${option.minutes}분, ${option.transferText}, 지금 떠나면 $arrival 도착" + (route.detail?.let { ", $it" } ?: "")
    } else {
        "${route.from}에서 ${route.to}, 경로를 찾지 못했습니다"
    }
    val lines = option?.legs?.map { it.line }?.distinctBy { it.name } ?: emptyList()
    Box(modifier) {
        CompositionLocalProvider(LocalViewConfiguration provides quick) {
        TicketCard(
            Modifier
                .combinedClickable(
                    interactionSource = null, indication = null,
                    onLongClickLabel = "더 보기", onLongClick = { onHeld(true) },
                    onClickLabel = onClickLabel, onClick = { onClick?.invoke() },
                )
                .clearAndSetSemantics { contentDescription = spoken },
            border = lines.map { rgb(it.hex) },
            top = {
                Column(Modifier.padding(top = 6.dp, bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(22.dp)) {
                    // 항공권의 편명 줄에 해당한다: 타는 노선들과, 경유역·알림 시각.
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        lines.forEach { LineBadge(it, compact = true) }
                        androidx.compose.animation.AnimatedVisibility(visible = here) {
                            Label(
                                "여기서 출발", TextSize.caption2, FontWeight.SemiBold, p.onBlock, maxLines = 1,
                                modifier = Modifier.padding(start = 2.dp).clip(CircleShape).background(p.onBlock.copy(alpha = 0.12f)).padding(horizontal = 8.dp, vertical = 3.dp),
                            )
                        }
                        Spacer(Modifier.weight(1f))
                        if (!summaryOnly) route.detail?.let { Eyebrow(it, color = p.onBlock) }
                    }
                    TicketEndpoints(route.from, route.to, "지금", arrival, option?.let { "약 ${it.minutes}분" }, option?.transferText, summaryOnly)
                }
            },
            stub = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (option != null) {
                        TicketField("정차", "${option.stops}개 역", Modifier.weight(1f))
                        TicketField("환승역", option.transferStations, Modifier.weight(1f))
                    } else {
                        Label("경로를 찾지 못했습니다", TextSize.subheadline, FontWeight.SemiBold, p.onBlock, Modifier.weight(1f))
                    }
                    TicketBarcode(route.id, Modifier.width(58.dp).height(25.dp).alpha(0.6f))
                }
            },
        )
        }
        DropdownMenu(expanded = menu, onDismissRequest = { onHeld(false) }) {
            DropdownMenuItem(text = { Label("편집") }, onClick = { onHeld(false); onEdit() })
            DropdownMenuItem(text = { Label("즐겨찾기에서 빼기") }, onClick = { onHeld(false); onDelete() })
        }
    }
}

// 한쪽 끝: 이름표, 큰 역 이름, 그 아래 시각.
@Composable
private fun Endpoint(title: String, name: String, time: String?, alignment: Alignment.Horizontal, detail: Modifier) {
    val p = LocalPalette.current
    // 겹쳐 둔 묶음 안이면, 출발역 이름이 그려진 자리를 알려 장을 어디까지 내밀지 정하게 한다.
    val report = LocalTicketPeek.current.takeIf { title == "출발" }
    Column(horizontalAlignment = alignment, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Eyebrow(title, color = p.onBlock)
        Label(
            name, TextSize.title, p.displayWeight, p.onBlock, maxLines = 1,
            modifier = if (report != null) Modifier.onGloballyPositioned { report(it) } else Modifier,
        )
        if (time != null) Label(time, TextSize.subheadline, FontWeight.Medium, p.onBlock, modifier = detail, maxLines = 1)
    }
}

// 역 이름과 열차를 잇는 점선
@Composable
private fun Dots() {
    val color = LocalPalette.current.onBlock
    Box(
        Modifier.drawBehind {
            drawLine(
                color, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), strokeWidth = 2.dp.toPx(), cap = StrokeCap.Round,
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(0.1f, 5.dp.toPx())),
            )
        },
    )
}

// 승차권에 적는 항목 하나: 작은 이름표와 그 아래 값. 항공권의 탑승구·좌석 칸처럼 나란히 놓는다.
@Composable
fun TicketField(title: String, value: String, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Eyebrow(title, color = p.onBlock)
        androidx.compose.animation.Crossfade(value, label = "ticket-field") {
            Label(it, TextSize.body, FontWeight.SemiBold, p.onBlock)
        }
    }
}

// 승차권 끝에 찍는 바코드 모양. 뜻이 있는 부호가 아니라, 승차권이라는 것을 한눈에 알리는 꾸밈이다.
// 무늬는 `seed`로 정해서 승차권마다 다르고, 같은 승차권은 늘 같다.
@Composable
fun TicketBarcode(seed: String, modifier: Modifier = Modifier) {
    val color = LocalPalette.current.onBlock
    val widths = remember(seed) { Barcode.widths(seed) }
    Box(
        modifier.drawBehind {
            val unit = size.width / widths.sum()
            var x = 0f
            widths.forEachIndexed { index, width ->
                if (index % 2 == 0) drawRect(color, Offset(x, 0f), Size(width * unit, size.height))
                x += width * unit
            }
        },
    )
}

// 승차권의 모양: 모서리가 둥근 네모에서, 떼어 내는 쪽(`stub`)이 시작하는 높이의 양옆을 반원으로 파낸다.
private data class TicketShape(val radius: Float, val notch: Float, val stub: Float) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val body = Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, size), CornerRadius(radius))) }
        // 높이를 재기 전에는 홈 없이 그린다.
        if (stub <= 0f || stub >= size.height) return Outline.Generic(body)
        val seam = size.height - stub
        val holes = Path().apply {
            addOval(Rect(Offset(0f, seam), notch))
            addOval(Rect(Offset(size.width, seam), notch))
        }
        return Outline.Generic(Path.combine(PathOperation.Difference, body, holes))
    }
}
