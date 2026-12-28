package io.github.superrookiee.station.ui

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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
    val More = icon("more", "M6,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2zM18,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2zM12,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2z")
    val Add = icon("add", "M19,13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z")
    val Clock = icon(
        "clock",
        "M11.99,2C6.47,2 2,6.48 2,12s4.47,10 9.99,10C17.52,22 22,17.52 22,12S17.52,2 11.99,2zM12,20c-4.42,0 -8,-3.58 -8,-8s3.58,-8 8,-8 8,3.58 8,8 -3.58,8 -8,8zM12.5,7H11v6l5.25,3.15 0.75,-1.23 -4.5,-2.67z",
    )
    val Info = icon("info", "M12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM13,17h-2v-6h2v6zM13,9h-2V7h2v2z")
    val Warning = icon("warning", "M1,21h22L12,2 1,21zM13,18h-2v-2h2v2zM13,14h-2v-4h2v4z")
    // 선으로 그린 아이콘. `strokes`는 선으로, `fills`는 채워서 그린다.
    private fun drawn(name: String, strokes: List<String> = emptyList(), fills: List<String> = emptyList(), width: Float = 1.8f): ImageVector {
        val builder = ImageVector.Builder(name = name, defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
        for (path in strokes) {
            builder.addPath(
                pathData = PathParser().parsePathString(path).toNodes(), stroke = SolidColor(Color.Black), strokeLineWidth = width,
                strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round,
            )
        }
        for (path in fills) builder.addPath(pathData = PathParser().parsePathString(path).toNodes(), fill = SolidColor(Color.Black))
        return builder.build()
    }

    // 원 하나를 경로로
    private fun circle(cx: Float, cy: Float, r: Float) = "M${cx - r},${cy}a$r,$r 0 1,0 ${r * 2},0a$r,$r 0 1,0 ${-r * 2},0z"

    // 출발: 가는 고리 안의 작은 점
    val Origin = drawn("origin", strokes = listOf(circle(12f, 12f, 8.6f)), fills = listOf(circle(12f, 12f, 3.2f)))

    // 경유: 고리 안에서 오른쪽으로 꺾이는 화살표
    val Via = drawn(
        "via",
        strokes = listOf(circle(12f, 12f, 8.6f), "M9.3,16V12.6a1.6,1.6 0 0,1 1.6,-1.6H14"),
        fills = listOf("M13.4,8.1L16.6,11L13.4,13.9z"),
    )

    // 도착: 바닥에 꽂힌 핀
    val Place = drawn(
        "place",
        strokes = listOf("M12,9.4V17.4", "M8.6,15.4C6.4,15.9 5,16.8 5,17.8C5,19.4 8.1,20.6 12,20.6S19,19.4 19,17.8C19,16.8 17.6,15.9 15.4,15.4"),
        fills = listOf(circle(12f, 6.4f, 3.3f)),
    )
    val Map = icon(
        "map",
        "M20.5,3l-0.16,0.03L15,5.1 9,3 3.36,4.9c-0.21,0.07 -0.36,0.25 -0.36,0.48V20.5c0,0.28 0.22,0.5 0.5,0.5l0.16,-0.03L9,18.9l6,2.1 5.64,-1.9c0.21,-0.07 0.36,-0.25 0.36,-0.48V3.5c0,-0.28 -0.22,-0.5 -0.5,-0.5zM10,5.47l4,1.4v11.66l-4,-1.4V5.47zM5,6.46l3,-1.01v11.7l-3,1.16V6.46zM19,17.54l-3,1.01V6.86l3,-1.16v11.84z",
    )
    val Settings = icon(
        "settings",
        "M19.43,12.98c0.04,-0.32 0.07,-0.64 0.07,-0.98 0,-0.34 -0.03,-0.66 -0.07,-0.98l2.11,-1.65c0.19,-0.15 0.24,-0.42 0.12,-0.64l-2,-3.46c-0.09,-0.16 -0.26,-0.25 -0.44,-0.25 -0.06,0 -0.12,0.01 -0.17,0.03l-2.49,1c-0.52,-0.4 -1.08,-0.73 -1.69,-0.98l-0.38,-2.65C14.46,2.18 14.25,2 14,2h-4c-0.25,0 -0.46,0.18 -0.49,0.42l-0.38,2.65c-0.61,0.25 -1.17,0.59 -1.69,0.98l-2.49,-1c-0.06,-0.02 -0.12,-0.03 -0.18,-0.03 -0.17,0 -0.34,0.09 -0.43,0.25l-2,3.46c-0.13,0.22 -0.07,0.49 0.12,0.64l2.11,1.65c-0.04,0.32 -0.07,0.65 -0.07,0.98 0,0.33 0.03,0.66 0.07,0.98l-2.11,1.65c-0.19,0.15 -0.24,0.42 -0.12,0.64l2,3.46c0.09,0.16 0.26,0.25 0.44,0.25 0.06,0 0.12,-0.01 0.17,-0.03l2.49,-1c0.52,0.4 1.08,0.73 1.69,0.98l0.38,2.65c0.03,0.24 0.24,0.42 0.49,0.42h4c0.25,0 0.46,-0.18 0.49,-0.42l0.38,-2.65c0.61,-0.25 1.17,-0.59 1.69,-0.98l2.49,1c0.06,0.02 0.12,0.03 0.18,0.03 0.17,0 0.34,-0.09 0.43,-0.25l2,-3.46c0.12,-0.22 0.07,-0.49 -0.12,-0.64l-2.11,-1.65zM17.45,11.27c0.04,0.31 0.05,0.52 0.05,0.73 0,0.21 -0.02,0.43 -0.05,0.73l-0.14,1.13 0.89,0.7 1.08,0.84 -0.7,1.21 -1.27,-0.51 -1.04,-0.42 -0.9,0.68c-0.43,0.32 -0.84,0.56 -1.25,0.73l-1.06,0.43 -0.16,1.13 -0.2,1.35h-1.4l-0.19,-1.35 -0.16,-1.13 -1.06,-0.43c-0.43,-0.18 -0.83,-0.41 -1.23,-0.71l-0.91,-0.7 -1.06,0.43 -1.27,0.51 -0.7,-1.21 1.08,-0.84 0.89,-0.7 -0.14,-1.13c-0.03,-0.31 -0.05,-0.54 -0.05,-0.74s0.02,-0.43 0.05,-0.73l0.14,-1.13 -0.89,-0.7 -1.08,-0.84 0.7,-1.21 1.27,0.51 1.04,0.42 0.9,-0.68c0.43,-0.32 0.84,-0.56 1.25,-0.73l1.06,-0.43 0.16,-1.13 0.2,-1.35h1.39l0.19,1.35 0.16,1.13 1.06,0.43c0.43,0.18 0.83,0.41 1.23,0.71l0.91,0.7 1.06,-0.43 1.27,-0.51 0.7,1.21 -1.07,0.85 -0.89,0.7 0.14,1.13zM12,8c-2.21,0 -4,1.79 -4,4s1.79,4 4,4 4,-1.79 4,-4 -1.79,-4 -4,-4zM12,14c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2,0.9 2,2 -0.9,2 -2,2z",
    )
    val MyLocation = icon(
        "my-location",
        "M12,8c-2.21,0 -4,1.79 -4,4s1.79,4 4,4 4,-1.79 4,-4 -1.79,-4 -4,-4zM20.94,11c-0.46,-4.17 -3.77,-7.48 -7.94,-7.94V1h-2v2.06C6.83,3.52 3.52,6.83 3.06,11H1v2h2.06c0.46,4.17 3.77,7.48 7.94,7.94V23h2v-2.06c4.17,-0.46 7.48,-3.77 7.94,-7.94H23v-2h-2.06zM12,19c-3.87,0 -7,-3.13 -7,-7s3.13,-7 7,-7 7,3.13 7,7 -3.13,7 -7,7z",
    )
    val NearMe = icon("near-me", "M21,3L3,10.53v0.98l6.84,2.65L12.48,21h0.98L21,3z")
    val Edit = icon(
        "edit",
        "M3,17.25V21h3.75L17.81,9.94l-3.75,-3.75L3,17.25zM20.71,7.04c0.39,-0.39 0.39,-1.02 0,-1.41l-2.34,-2.34c-0.39,-0.39 -1.02,-0.39 -1.41,0l-1.83,1.83 3.75,3.75 1.83,-1.83z",
    )
    val Work = icon(
        "work",
        "M20,6h-4V4c0,-1.11 -0.89,-2 -2,-2h-4c-1.11,0 -2,0.89 -2,2v2H4c-1.11,0 -1.99,0.89 -1.99,2L2,19c0,1.11 0.89,2 2,2h16c1.11,0 2,-0.89 2,-2V8c0,-1.11 -0.89,-2 -2,-2zM14,6h-4V4h4v2z",
    )
    val Home = icon("home", "M10,20v-6h4v6h5v-8h3L12,3 2,12h3v8z")
    val Bell = icon(
        "bell",
        "M12,22c1.1,0 2,-0.9 2,-2h-4c0,1.1 0.89,2 2,2zM18,16v-5c0,-3.07 -1.64,-5.64 -4.5,-6.32V4c0,-0.83 -0.67,-1.5 -1.5,-1.5s-1.5,0.67 -1.5,1.5v0.68C7.63,5.36 6,7.92 6,11v5l-2,2v1h16v-1l-2,-2z",
    )
    val Walk = icon(
        "walk",
        "M13.5,5.5c1.1,0 2,-0.9 2,-2s-0.9,-2 -2,-2 -2,0.9 -2,2 0.9,2 2,2zM9.8,8.9L7,23h2.1l1.8,-8 2.1,2v6h2v-7.5l-2.1,-2 0.6,-3C14.8,12 16.8,13 19,13v-2c-1.9,0 -3.5,-1 -4.3,-2.4l-1,-1.6c-0.4,-0.6 -1,-1 -1.7,-1 -0.3,0 -0.5,0.1 -0.8,0.1L6,8.3V13h2V9.6l1.8,-0.7",
    )
    val Speaker = icon(
        "speaker",
        "M3,9v6h4l5,5V4L7,9H3zM16.5,12c0,-1.77 -1.02,-3.29 -2.5,-4.03v8.05c1.48,-0.73 2.5,-2.25 2.5,-4.02zM14,3.23v2.06c2.89,0.86 5,3.54 5,6.71s-2.11,5.85 -5,6.71v2.06c4.01,-0.91 7,-4.49 7,-8.77s-2.99,-7.86 -7,-8.77z",
    )
    val Sun = icon(
        "sun",
        "M6.76,4.84l-1.8,-1.79 -1.41,1.41 1.79,1.79 1.42,-1.41zM4,10.5L1,10.5v2h3v-2zM13,0.55h-2L11,3.5h2L13,0.55zM20.45,4.46l-1.41,-1.41 -1.79,1.79 1.41,1.41 1.79,-1.79zM17.24,18.16l1.79,1.8 1.41,-1.41 -1.8,-1.79 -1.4,1.4zM20,10.5v2h3v-2h-3zM12,5.5c-3.31,0 -6,2.69 -6,6s2.69,6 6,6 6,-2.69 6,-6 -2.69,-6 -6,-6zM11,22.45h2L13,19.5h-2v2.95zM3.55,18.54l1.41,1.41 1.79,-1.8 -1.41,-1.41 -1.79,1.8z",
    )
    val HalfCircle = icon(
        "half-circle",
        "M12,22c5.52,0 10,-4.48 10,-10S17.52,2 12,2 2,6.48 2,12s4.48,10 10,10zM13,4.07c3.94,0.49 7,3.85 7,7.93s-3.05,7.44 -7,7.93V4.07z",
    )
    val Palette = icon(
        "palette",
        "M12,3c-4.97,0 -9,4.03 -9,9s4.03,9 9,9c0.83,0 1.5,-0.67 1.5,-1.5 0,-0.39 -0.15,-0.74 -0.39,-1.01 -0.23,-0.26 -0.38,-0.61 -0.38,-0.99 0,-0.83 0.67,-1.5 1.5,-1.5L16,16c2.76,0 5,-2.24 5,-5 0,-4.42 -4.03,-8 -9,-8zM6.5,12c-0.83,0 -1.5,-0.67 -1.5,-1.5S5.67,9 6.5,9 8,9.67 8,10.5 7.33,12 6.5,12zM9.5,8C8.67,8 8,7.33 8,6.5S8.67,5 9.5,5s1.5,0.67 1.5,1.5S10.33,8 9.5,8zM14.5,8c-0.83,0 -1.5,-0.67 -1.5,-1.5S13.67,5 14.5,5s1.5,0.67 1.5,1.5S15.33,8 14.5,8zM17.5,12c-0.83,0 -1.5,-0.67 -1.5,-1.5S16.67,9 17.5,9s1.5,0.67 1.5,1.5 -0.67,1.5 -1.5,1.5z",
    )
    val TextFormat = icon("text-format", "M5,4v3h5.5v12h3V7H19V4z")
    val Key = icon(
        "key",
        "M12.65,10C11.83,7.67 9.61,6 7,6c-3.31,0 -6,2.69 -6,6s2.69,6 6,6c2.61,0 4.83,-1.67 5.65,-4H17v4h4v-4h2v-4H12.65zM7,14c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2,0.9 2,2 -0.9,2 -2,2z",
    )
    val Lock = icon(
        "Lock",
        "M18,8h-1L17,6c0,-2.76 -2.24,-5 -5,-5S7,3.24 7,6v2L6,8c-1.1,0 -2,0.9 -2,2v10c0,1.1 0.9,2 2,2h12c1.1,0 2,-0.9 2,-2L20,10c0,-1.1 -0.9,-2 -2,-2zM12,17c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2,0.9 2,2 -0.9,2 -2,2zM15.1,8L8.9,8L8.9,6c0,-1.71 1.39,-3.1 3.1,-3.1 1.71,0 3.1,1.39 3.1,3.1v2z",
    )
    val CheckCircle = icon(
        "check-circle",
        "M12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM10,17l-5,-5 1.41,-1.41L10,14.17l7.59,-7.59L19,8l-9,9z",
    )
    val Circle = icon(
        "circle",
        "M12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM12,20c-4.42,0 -8,-3.58 -8,-8s3.58,-8 8,-8 8,3.58 8,8 -3.58,8 -8,8z",
    )
    val Eye = icon(
        "eye",
        "M12,4.5C7,4.5 2.73,7.61 1,12c1.73,4.39 6,7.5 11,7.5s9.27,-3.11 11,-7.5c-1.73,-4.39 -6,-7.5 -11,-7.5zM12,17c-2.76,0 -5,-2.24 -5,-5s2.24,-5 5,-5 5,2.24 5,5 -2.24,5 -5,5zM12,9c-1.66,0 -3,1.34 -3,3s1.34,3 3,3 3,-1.34 3,-3 -1.34,-3 -3,-3z",
    )
    val EyeOff = icon(
        "eye-off",
        "M12,7c2.76,0 5,2.24 5,5 0,0.65 -0.13,1.26 -0.36,1.83l2.92,2.92c1.51,-1.26 2.7,-2.89 3.43,-4.75 -1.73,-4.39 -6,-7.5 -11,-7.5 -1.4,0 -2.74,0.25 -3.98,0.7l2.16,2.16C10.74,7.13 11.35,7 12,7zM2,4.27l2.28,2.28 0.46,0.46C3.08,8.3 1.78,10.02 1,12c1.73,4.39 6,7.5 11,7.5 1.55,0 3.03,-0.3 4.38,-0.84l0.42,0.42L19.73,22 21,20.73 3.27,3 2,4.27zM7.53,9.8l1.55,1.55c-0.05,0.21 -0.08,0.43 -0.08,0.65 0,1.66 1.34,3 3,3 0.22,0 0.44,-0.03 0.65,-0.08l1.55,1.55c-0.67,0.33 -1.41,0.53 -2.2,0.53 -2.76,0 -5,-2.24 -5,-5 0,-0.79 0.2,-1.53 0.53,-2.2zM11.84,9.02l3.15,3.15 0.02,-0.16c0,-1.66 -1.34,-3 -3,-3l-0.17,0.01z",
    )
    val Swap = icon("swap", "M16,17.01V10h-2v7.01h-3L15,21l4,-3.99h-3zM9,3L5,6.99h3V14h2V6.99h3L9,3z")
    val ChevronRight = icon("chevron-right", "M10,6L8.59,7.41 13.17,12l-4.58,4.59L10,18l6,-6z")
    val ArrowOut = icon("arrow-out", "M9,5v2h6.59L4,18.59 5.41,20 17,8.41V15h2V5z")
    val Star = icon("star", "M12,17.27L18.18,21l-1.64,-7.03L22,9.24l-7.19,-0.61L12,2 9.19,8.63 2,9.24l5.46,4.73L5.82,21z")
    val Remove = icon("remove", "M19,13H5v-2h14v2z")
    val Delete = icon("delete", "M6,19c0,1.1 0.9,2 2,2h8c1.1,0 2,-0.9 2,-2V7H6v12zM19,4h-3.5l-1,-1h-5l-1,1H5v2h14V4z")
    // 줄을 끌어 옮기는 손잡이
    val DragHandle = icon("drag-handle", "M20,9H4v2h16V9zM4,15h16v-2H4v2z")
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
    // 여러 줄로 넘어갈 수 있는 글은 낱말 단위로 줄을 바꾼다. 읽어 주는 글에는 이음표가 섞이지 않게 원래 글을 둔다.
    if (maxLines == 1) {
        BasicText(text, modifier, style = textStyle(size, weight, color), maxLines = 1, overflow = TextOverflow.Ellipsis)
    } else {
        val shown = remember(text) { keepWords(text) }
        BasicText(
            shown, if (shown === text) modifier else modifier.semantics { this.text = AnnotatedString(text) },
            style = textStyle(size, weight, color), maxLines = maxLines, overflow = TextOverflow.Ellipsis,
        )
    }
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
    BasicText(text, modifier, style = textStyle(TextSize.caption, FontWeight.Medium, color).copy(letterSpacing = 0.6.sp), maxLines = 1)
}

// 구역 제목 옆에 두는 작은 알약 단추의 모양
@Composable
fun HeaderPill(text: String, modifier: Modifier = Modifier, icon: ImageVector? = null) {
    val p = LocalPalette.current
    Row(
        modifier
            .clip(CircleShape)
            .background(p.surfaceSoft)
            .border(1.dp, p.hairline, CircleShape)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = p.ink, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(6.dp))
        }
        Label(text, TextSize.footnote, FontWeight.SemiBold, maxLines = 1)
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

// 옅은 그림자를 깐 카드 바탕. 바탕에서 살짝 떠 보일 만큼만 깔고, 어두운 화면에서는 가는 선을 두른다.
@Composable
fun Modifier.card(color: Color = LocalPalette.current.row, radius: Dp = LocalPalette.current.radiusLarge, outlined: Boolean = true): Modifier {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(radius)
    return this
        .shadow(if (p.dark) 0.dp else 3.dp, shape, clip = false, ambientColor = Color.Black.copy(alpha = 0.5f), spotColor = Color.Black.copy(alpha = 0.35f))
        .clip(shape)
        .background(color)
        .then(if (outlined && p.dark) Modifier.border(1.dp, p.hairline, shape) else Modifier)
}

// 덧붙이는 설명. 회색으로 죽이지 않고 작은 글씨로만 낮춘다.
@Composable
fun Note(text: String, modifier: Modifier = Modifier, color: Color = LocalPalette.current.ink) {
    Label(text, TextSize.footnote, color = color, modifier = modifier)
}

// 카드 아래에 붙이는 작은 도움말. 설명(`Note`)보다 한 단계 작다.
@Composable
fun FinePrint(text: String, modifier: Modifier = Modifier) {
    Label(text, TextSize.caption, modifier = modifier)
}

// 색 판 색 동그라미에 아이콘을 넣은 것. 설정 목록의 줄마다 하나씩 붙는다.
@Composable
fun IconBubble(icon: ImageVector, color: Color = LocalPalette.current.blockExtra, size: Dp = 30.dp) {
    Box(Modifier.size(size).background(color, CircleShape).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null, tint = LocalPalette.current.onBlock, modifier = Modifier.size(size * 0.55f))
    }
}

// 설정 목록의 한 줄에 쓰는 이름표: 아이콘, 제목, 작은 설명.
@Composable
fun SettingLabel(icon: ImageVector, title: String, modifier: Modifier = Modifier, color: Color = LocalPalette.current.blockExtra, subtitle: String? = null) {
    Row(modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        IconBubble(icon, color)
        Spacer(Modifier.width(12.dp))
        androidx.compose.foundation.layout.Column {
            Label(title)
            if (subtitle != null) {
                Spacer(Modifier.size(2.dp))
                Label(subtitle, TextSize.caption)
            }
        }
    }
}

// 줄 오른쪽 끝의 화살표.
@Composable
fun Chevron() {
    Icon(Icons.ChevronRight, contentDescription = null, tint = LocalPalette.current.ink, modifier = Modifier.size(18.dp))
}

// 동그란 아이콘 버튼. 색 판 위에 놓을 때는 `onBlock`을 켠다.
@Composable
fun CircleIconButton(
    icon: ImageVector,
    description: String,
    modifier: Modifier = Modifier,
    size: Dp = 40.dp,
    onBlock: Boolean = false,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val p = LocalPalette.current
    Box(
        modifier
            .size(size)
            .clip(CircleShape)
            .background(if (onBlock) p.blockControl else p.surfaceSoft)
            .pressClickable(wash = if (onBlock) p.onBlock else p.ink, enabled = enabled, onClickLabel = description, onClick = onClick)
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = if (onBlock) p.onBlock else p.ink, modifier = Modifier.size(size * 0.47f))
    }
}

// 알약 모양 버튼. 글씨로 된 버튼은 모두 이 모양이다. `primary`는 글씨 색 바탕의 주된 동작이다.
@Composable
fun PillButton(text: String, modifier: Modifier = Modifier, primary: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    val p = LocalPalette.current
    Box(
        modifier
            .heightIn(min = 44.dp)
            .clip(CircleShape)
            .background(if (primary) p.ink else p.surfaceSoft)
            .pressClickable(
                wash = if (primary) p.onInk else p.ink, enabled = enabled,
                feedback = if (primary) HapticFeedbackType.Confirm else HapticFeedbackType.TextHandleMove,
                onClick = onClick,
            )
            .alpha(if (enabled) 1f else 0.4f)
            .padding(horizontal = 20.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        Label(text, TextSize.subheadline, FontWeight.SemiBold, if (primary) p.onInk else p.ink, maxLines = 1)
    }
}

// 누를 수 있게 하고, 누르는 동안 바탕에 글씨 색(`wash`)을 덧씌운다. 가볍게 진동도 한다.
// 바탕만 어둡게 하면 바탕이 원래 어두운 테마에서는 티가 나지 않으므로, 어느 테마에서나 바탕과 가장 다른 색인 글씨 색을 섞는다.
// 모양대로 잘린 뒤(`clip`)에 붙인다.
@Composable
fun Modifier.pressClickable(
    wash: Color,
    enabled: Boolean = true,
    onClickLabel: String? = null,
    role: Role = Role.Button,
    feedback: HapticFeedbackType = HapticFeedbackType.TextHandleMove,
    onClick: () -> Unit,
): Modifier {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val haptics = LocalHapticFeedback.current
    val amount by animateFloatAsState(if (pressed) 1f else 0f, tween(if (pressed) 55 else 180), label = "press")
    // 스크롤로 취소된 터치에는 울리지 않고, 짧게 탭해도 한 번만 울린다.
    return this
        .clickable(interactionSource = source, indication = null, enabled = enabled, onClickLabel = onClickLabel, role = role) {
            haptics.performHapticFeedback(feedback)
            onClick()
        }
        .graphicsLayer {
            scaleX = 1f - 0.025f * amount
            scaleY = scaleX
        }
        .drawWithContent {
            drawContent()
            if (amount > 0f) drawRect(wash.copy(alpha = 0.18f * amount))
        }
}

// 선택 표시가 바뀌어도 글과 카드의 자리는 움직이지 않게 한다.
@Composable
fun SelectionMark(selected: Boolean, inactive: Color) {
    val p = LocalPalette.current
    Crossfade(selected, Modifier.size(24.dp), animationSpec = tween(160), label = "selection") { on ->
        Icon(
            if (on) Icons.CheckCircle else Icons.Circle, contentDescription = null,
            tint = if (on) p.ink else inactive, modifier = Modifier.size(24.dp),
        )
    }
}

// 켜고 끄는 스위치. 켜짐 색은 테마의 것을 쓴다.
@Composable
fun AppSwitch(checked: Boolean, onChange: ((Boolean) -> Unit)?, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    Switch(
        checked, onChange, modifier,
        colors = SwitchDefaults.colors(
            checkedTrackColor = p.success, checkedThumbColor = Color.White, checkedBorderColor = Color.Transparent,
            uncheckedTrackColor = p.surfaceSoft, uncheckedThumbColor = Color.White, uncheckedBorderColor = p.hairline,
        ),
    )
}

// 시스템이 그리는 알림창의 가장자리. 바탕과 칸의 색이 같은 테마에서도 창의 테두리가 보이게 한다.
@Composable
fun Modifier.dialogEdge(): Modifier = border(1.dp, LocalPalette.current.hairline, RoundedCornerShape(28.dp))
