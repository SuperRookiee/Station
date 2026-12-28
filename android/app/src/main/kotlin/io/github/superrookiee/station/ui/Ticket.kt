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
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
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
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.RouteOption
import java.time.ZonedDateTime

// 화면에 적는 소요 시간(분). 1분보다 짧게 적지 않는다.
val RouteOption.minutes: Int get() = maxOf(1, Math.round(seconds / 60).toInt())
val RouteOption.transferText: String get() = (legs.size - 1).let { if (it == 0) "환승 없음" else "환승 ${it}회" }

// "오전 8:34"
private fun clock(time: ZonedDateTime): String {
    val shown = if (time.hour % 12 == 0) 12 else time.hour % 12
    return "${if (time.hour < 12) "오전" else "오후"} $shown:${time.minute.toString().padStart(2, '0')}"
}

// 점선 양 끝을 파낸 반원의 반지름
private val NOTCH = 9.dp

// 홈 맨 위의 승차권: 지금 탈 만한 즐겨찾기 경로 하나를 크게 보여 준다. 이 화면의 색 판이다.
//
// 항공권의 문법을 빌렸다. 출발과 도착을 양 끝에 같은 크기로 적고, 그 사이에 소요 시간과 환승을 놓고,
// 역 이름 아래에는 떠나는 때와 닿는 때를 적는다. 점선 아래의 떼어 내는 쪽에는 출발 버튼을 둔다.
// 시각은 역 사이 운행 시간으로 어림한 것이라 조회 횟수를 쓰지 않는다.
@Composable
fun Ticket(
    route: FavoriteRoute,
    // 이 길로 떠나면 고르게 될 경로. 찾지 못했으면 null.
    option: RouteOption?,
    now: ZonedDateTime,
    modifier: Modifier = Modifier,
    onStart: () -> Unit,
    onEdit: () -> Unit,
) {
    val p = LocalPalette.current
    val density = LocalDensity.current
    // 떼어 내는 쪽의 높이. 이것을 알아야 홈을 점선 자리에 팔 수 있다.
    var stub by remember { mutableIntStateOf(0) }
    val shape = remember(stub, p.radiusLarge, density) {
        with(density) { TicketShape(p.radiusLarge.toPx(), NOTCH.toPx(), stub.toFloat()) }
    }
    // 지금 떠나면 닿는 시각. 열차를 기다리는 시간이 빠진 어림이라 "쯤"을 붙인다.
    val arrival = option?.let { "${clock(now.plusSeconds(it.seconds.toLong()))}쯤" }
    val spoken = if (option != null) {
        "${route.from}에서 ${route.to}, 약 ${option.minutes}분, ${option.transferText}, 지금 떠나면 $arrival 도착" + (route.detail?.let { ", $it" } ?: "")
    } else {
        "${route.from}에서 ${route.to}, 경로를 찾지 못했습니다"
    }

    Column(
        modifier
            .fillMaxWidth()
            .shadow(if (p.dark) 0.dp else 3.dp, shape, clip = false, ambientColor = Color.Black.copy(alpha = 0.5f), spotColor = Color.Black.copy(alpha = 0.35f))
            .clip(shape)
            .background(p.blockRoute)
            // 색 판이 화면 모드를 따르는 테마는 어두운 화면에서 바탕과 붙어 보이므로 가는 선을 두른다.
            .then(if (p.blocksFollowScheme && p.dark) Modifier.border(1.dp, p.hairline, shape) else Modifier),
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(start = CardMetrics.padding, end = CardMetrics.padding, top = 18.dp, bottom = 20.dp)
                .clearAndSetSemantics { contentDescription = spoken },
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // 항공권의 편명 줄에 해당한다: 타는 노선들과, 경유역·알림 시각.
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                option?.legs?.map { it.line }?.distinctBy { it.name }?.forEach { LineBadge(it, compact = true) }
                Spacer(Modifier.weight(1f))
                route.detail?.let { Eyebrow(it, color = p.onBlock) }
            }

            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val measurer = rememberTextMeasurer()
                val style = textStyle(TextSize.title, p.displayWeight, p.onBlock)
                val names = with(density) {
                    (measurer.measure(route.from, style).size.width + measurer.measure(route.to, style).size.width).toDp()
                }
                if (names + 72.dp + 24.dp <= maxWidth) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Endpoint("출발", route.from, "지금", Alignment.Start)
                        Column(
                            Modifier.weight(1f).padding(horizontal = 12.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            if (option != null) Eyebrow("약 ${option.minutes}분", color = p.onBlock)
                            Track()
                            if (option != null) Eyebrow(option.transferText, color = p.onBlock)
                        }
                        Endpoint("도착", route.to, arrival, Alignment.End)
                    }
                } else {
                    // 역 이름이 길거나 글씨를 키워 나란히 놓을 수 없으면 위아래로 쌓는다.
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Endpoint("출발", route.from, "지금", Alignment.Start)
                        if (option != null) Eyebrow("약 ${option.minutes}분 · ${option.transferText}", color = p.onBlock)
                        Endpoint("도착", route.to, arrival, Alignment.Start)
                    }
                }
            }
        }

        // 떼어 내는 자리의 점선. 자리를 차지하지 않고 두 쪽의 경계 위에 긋는다.
        Box(
            Modifier.fillMaxWidth().height(0.dp).padding(horizontal = NOTCH + 6.dp).drawBehind {
                drawLine(
                    p.onBlock.copy(alpha = 0.55f), Offset(0f, 0f), Offset(size.width, 0f), strokeWidth = 1.5.dp.toPx(), cap = StrokeCap.Round,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 6.dp.toPx())),
                )
            },
        )

        Row(
            Modifier.fillMaxWidth().onSizeChanged { stub = it.height }.padding(horizontal = CardMetrics.padding, vertical = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            // 색 판 위에서는 글씨 색 바탕의 알약이 어느 테마에서나 가장 또렷하다.
            Box(
                Modifier
                    .weight(1f)
                    .heightIn(min = 46.dp)
                    .clip(CircleShape)
                    .background(p.onBlock)
                    .pressClickable(wash = p.blockRoute, enabled = option != null, onClickLabel = "이 경로로 안내를 시작합니다", onClick = onStart)
                    .alpha(if (option != null) 1f else 0.4f)
                    .padding(horizontal = 20.dp, vertical = 11.dp),
                contentAlignment = Alignment.Center,
            ) {
                Label("이 길로 출발", TextSize.body, FontWeight.SemiBold, p.blockRoute, maxLines = 1)
            }
            CircleIconButton(Icons.Edit, "이 경로 편집", size = 44.dp, onBlock = true, onClick = onEdit)
        }
    }
}

// 한쪽 끝: 이름표, 큰 역 이름, 그 아래 시각.
@Composable
private fun Endpoint(title: String, name: String, time: String?, alignment: Alignment.Horizontal) {
    val p = LocalPalette.current
    Column(horizontalAlignment = alignment, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Eyebrow(title, color = p.onBlock)
        Label(name, TextSize.title, p.displayWeight, p.onBlock, maxLines = 1)
        if (time != null) Label(time, TextSize.subheadline, FontWeight.Medium, p.onBlock, maxLines = 1)
    }
}

// 두 역을 잇는 길: 점선 가운데에 열차를 둔다.
@Composable
private fun Track() {
    val p = LocalPalette.current
    Row(Modifier.fillMaxWidth().widthIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Dots()
        Icon(Icons.Train, contentDescription = null, tint = p.onBlock, modifier = Modifier.size(16.dp))
        Dots()
    }
}

@Composable
private fun RowScope.Dots() {
    val color = LocalPalette.current.onBlock
    Box(
        Modifier.weight(1f).height(2.dp).drawBehind {
            drawLine(
                color, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), strokeWidth = 2.dp.toPx(), cap = StrokeCap.Round,
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(0.1f, 5.dp.toPx())),
            )
        },
    )
}

// 즐겨찾기 목록의 한 줄: 출발역과 도착역을 같은 굵기로 나란히 적고, 끝에 소요 시간을 둔다.
// 누르면 그 길로 떠나고, 길게 누르면 고치거나 뺄 수 있다.
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun FavoriteRow(route: FavoriteRoute, option: RouteOption?, onStart: () -> Unit, onEdit: () -> Unit, onDelete: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    Box {
        Row(
            Modifier
                .fillMaxWidth()
                .combinedClickable(
                    role = Role.Button,
                    onClickLabel = "이 경로로 안내를 시작합니다",
                    onLongClickLabel = "더 보기",
                    onLongClick = { menu = true },
                    onClick = onStart,
                )
                .padding(horizontal = CardMetrics.padding, vertical = 15.dp)
                .semantics(mergeDescendants = true) {
                    contentDescription = "${route.from}에서 ${route.to}" + (option?.let { ", 약 ${it.minutes}분" } ?: "") + (route.detail?.let { ", $it" } ?: "")
                },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f).clearAndSetSemantics {}, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Label(route.title, TextSize.body, FontWeight.SemiBold, maxLines = 1)
                route.detail?.let { Label(it, TextSize.caption, maxLines = 1) }
            }
            if (option != null) {
                Spacer(Modifier.width(8.dp))
                Label("${option.minutes}분", TextSize.subheadline, FontWeight.Medium, maxLines = 1, modifier = Modifier.clearAndSetSemantics {})
            }
        }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Label("편집") }, onClick = { menu = false; onEdit() })
            DropdownMenuItem(text = { Label("즐겨찾기에서 빼기") }, onClick = { menu = false; onDelete() })
        }
    }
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
