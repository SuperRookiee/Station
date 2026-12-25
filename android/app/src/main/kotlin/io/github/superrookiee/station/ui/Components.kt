package io.github.superrookiee.station.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.model.SubwayLine

// 화면에 쓰는 아이콘. 모양은 Material Icons(Apache License 2.0)의 것이다.
object Icons {
    private fun icon(name: String, path: String): ImageVector =
        ImageVector.Builder(name = name, defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
            .addPath(pathData = PathParser().parsePathString(path).toNodes(), fill = SolidColor(Color.Black))
            .build()

    val Back = icon("back", "M20,11H7.83l5.59,-5.59L12,4l-8,8 8,8 1.41,-1.41L7.83,13H20v-2z")
    val Search = icon(
        "search",
        "M15.5,14h-0.79l-0.28,-0.27C15.41,12.59 16,11.11 16,9.5 16,5.91 13.09,3 9.5,3S3,5.91 3,9.5 5.91,16 9.5,16c1.61,0 3.09,-0.59 4.23,-1.57l0.27,0.28v0.79l5,4.99L20.49,19l-4.99,-5zM9.5,14C7.01,14 5,11.99 5,9.5S7.01,5 9.5,5 14,7.01 14,9.5 11.99,14 9.5,14z",
    )
    val Close = icon("close", "M19,6.41L17.59,5 12,10.59 6.41,5 5,6.41 10.59,12 5,17.59 6.41,19 12,13.41 17.59,19 19,17.59 13.41,12z")
    val Add = icon("add", "M19,13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z")
    val Place = icon(
        "place",
        "M12,2C8.13,2 5,5.13 5,9c0,5.25 7,13 7,13s7,-7.75 7,-13c0,-3.87 -3.13,-7 -7,-7zM12,11.5c-1.38,0 -2.5,-1.12 -2.5,-2.5s1.12,-2.5 2.5,-2.5 2.5,1.12 2.5,2.5 -1.12,2.5 -2.5,2.5z",
    )
    val Clock = icon(
        "clock",
        "M11.99,2C6.47,2 2,6.48 2,12s4.47,10 9.99,10C17.52,22 22,17.52 22,12S17.52,2 11.99,2zM12,20c-4.42,0 -8,-3.58 -8,-8s3.58,-8 8,-8 8,3.58 8,8 -3.58,8 -8,8zM12.5,7H11v6l5.25,3.15 0.75,-1.23 -4.5,-2.67z",
    )
    val Info = icon("info", "M12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM13,17h-2v-6h2v6zM13,9h-2V7h2v2z")
    val Warning = icon("warning", "M1,21h22L12,2 1,21zM13,18h-2v-2h2v2zM13,14h-2v-4h2v4z")
    val Origin = icon(
        "origin",
        "M12,7c-2.76,0 -5,2.24 -5,5s2.24,5 5,5 5,-2.24 5,-5 -2.24,-5 -5,-5zM12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM12,20c-4.42,0 -8,-3.58 -8,-8s3.58,-8 8,-8 8,3.58 8,8 -3.58,8 -8,8z",
    )
    val Via = icon("via", "M19,15l-6,6 -1.42,-1.42L15.17,16H4V4h2v10h9.17l-3.59,-3.58L13,9l6,6z")
    val Train = icon(
        "train",
        "M12,2c-4,0 -8,0.5 -8,4v9.5C4,17.43 5.57,19 7.5,19L6,20.5v0.5h2.23l2,-2H14l2,2h2v-0.5L16.5,19c1.93,0 3.5,-1.57 3.5,-3.5L20,6c0,-3.5 -3.58,-4 -8,-4zM7.5,17c-0.83,0 -1.5,-0.67 -1.5,-1.5S6.67,14 7.5,14s1.5,0.67 1.5,1.5S8.33,17 7.5,17zM11,10L6,10L6,6h5v4zM13,10L13,6h5v4h-5zM16.5,17c-0.83,0 -1.5,-0.67 -1.5,-1.5s0.67,-1.5 1.5,-1.5 1.5,0.67 1.5,1.5 -0.67,1.5 -1.5,1.5z",
    )
}

// 글 한 줄. 색을 따로 주지 않으면 테마의 글씨 색으로 적는다.
@Composable
fun Label(
    text: String,
    size: androidx.compose.ui.unit.TextUnit = TextSize.body,
    weight: FontWeight = FontWeight.Normal,
    color: Color = LocalPalette.current.ink,
    modifier: Modifier = Modifier,
    maxLines: Int = Int.MAX_VALUE,
) {
    BasicText(text, modifier, style = textStyle(size, weight, color), maxLines = maxLines, overflow = TextOverflow.Ellipsis)
}

// 노선 배지: 노선 색 알약에 짧은 이름.
@Composable
fun LineBadge(line: SubwayLine, compact: Boolean = false, modifier: Modifier = Modifier) {
    val size = if (compact) 20.dp else 26.dp
    val pad = if (line.badge.length > 1) (if (compact) 6.dp else 8.dp) else 0.dp
    Box(
        modifier
            .defaultMinSize(minWidth = size, minHeight = size)
            .background(rgb(line.hex), CircleShape)
            .padding(horizontal = pad)
            .semantics { contentDescription = line.name },
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            line.badge,
            Modifier.clearAndSetSemantics {},
            style = textStyle(if (compact) TextSize.caption2 else TextSize.caption, FontWeight.Bold, if (line.darkTextOnBadge) Color.Black else Color.White),
            maxLines = 1,
        )
    }
}

// 목록에서 역 하나를 보여 주는 줄. 노선은 색 배지로 보인다.
@Composable
fun StationRow(name: String, modifier: Modifier = Modifier, icon: ImageVector? = null) {
    val p = LocalPalette.current
    val lines = StationDirectory.lines(name)
    Row(
        modifier.semantics(mergeDescendants = true) { contentDescription = "$name, ${lines.joinToString(", ") { it.name }}" },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(10.dp))
        }
        Label(name, maxLines = 1, modifier = Modifier.weight(1f).clearAndSetSemantics {})
        Spacer(Modifier.width(8.dp))
        // 노선이 많은 환승역은 다 들어가지 않으므로 넷까지만 보인다.
        Row(Modifier.clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            lines.take(4).forEach { LineBadge(it, compact = true) }
        }
    }
}

// 구역의 제목. 그 아래 카드가 무엇인지 먼저 읽히게 크고 굵게 적는다.
@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Label(text, TextSize.body, LocalPalette.current.displayWeight, modifier = modifier)
}

// 구역을 알리는 작은 이름표
@Composable
fun Eyebrow(text: String, modifier: Modifier = Modifier, color: Color = LocalPalette.current.ink) {
    Label(text, TextSize.caption, FontWeight.Medium, color, modifier)
}

// 구역 제목 옆에 두는 작은 알약 단추의 모양
@Composable
fun HeaderPill(text: String, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    Box(
        modifier
            .clip(CircleShape)
            .background(p.surfaceSoft)
            .border(1.dp, p.hairline, CircleShape)
            .padding(horizontal = 12.dp, vertical = 6.dp),
    ) {
        Label(text, TextSize.footnote, FontWeight.Medium)
    }
}

// 앱 아이콘을 작게 그린 것: 세 노선이 한 환승역에서 만나는 노선도 조각. (`Config/gen_icon.swift`와 같은 좌표)
@Composable
fun AppMark(size: Dp = 30.dp) {
    val p = LocalPalette.current
    val dark = p.dark
    val shape = RoundedCornerShape(size * 0.225f)
    Canvas(
        Modifier
            .size(size)
            .clip(shape)
            .background(if (dark) rgb(0x0B0B0D) else rgb(0xF7F7F9))
            .border(1.dp, p.hairline, shape)
            .clearAndSetSemantics {},
    ) {
        val unit = this.size.width / 1024f
        fun line(hex: Int, vararg points: Pair<Float, Float>) {
            val path = Path()
            points.forEachIndexed { i, (x, y) -> if (i == 0) path.moveTo(x * unit, y * unit) else path.lineTo(x * unit, y * unit) }
            drawPath(path, rgb(hex), style = Stroke(width = 96 * unit, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
        line(if (dark) 0xFF9A3D else 0xEF7C1C, -60f to 844f, 260f to 844f, 764f to 180f, 1084f to 180f)
        line(if (dark) 0x3D8BFF else 0x0052A4, 512f to -60f, 512f to 1084f)
        line(if (dark) 0x12B866 else 0x00A84D, -60f to 512f, 1084f to 512f)
        drawOval(if (dark) Color.White else rgb(0x111111), Offset(344 * unit, 344 * unit), Size(336 * unit, 336 * unit))
        drawOval(if (dark) rgb(0x0B0B0D) else Color.White, Offset(400 * unit, 400 * unit), Size(224 * unit, 224 * unit))
    }
}
