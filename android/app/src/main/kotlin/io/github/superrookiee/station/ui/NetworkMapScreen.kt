package io.github.superrookiee.station.ui

import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.animation.animateContentSize
import androidx.compose.runtime.LaunchedEffect
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import android.content.Context
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.activity.compose.BackHandler
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.model.NetworkMap
import io.github.superrookiee.station.model.SubwayLine
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback

// 처음 보일 때의 배율. 화면 너비에 역 열세 개쯤 들어온다.
private const val START_SCALE = 30f
private const val MAX_SCALE = 90f

// 이 배율부터 모든 역의 점을 그린다. 그 아래에서는 환승역과 종점만 그리고, 더 아래에서는 점을 그리지 않는다.
private const val ALL_STOPS_SCALE = 9f
private const val MAIN_STOPS_SCALE = 3f

// 이 배율부터 모든 역에 이름표를 붙인다. 그 아래에서는 환승역과 종점에만 붙인다.
private const val ALL_LABELS_SCALE = 20f

// 전체 노선도. 2호선을 원으로 두고 나머지 노선을 가로·세로·대각선으로 이은 도식이다 (실제 위치가 아니다).
// 끌어서 옮기고, 두 손가락이나 단추로 확대하며, 역을 누르면 그 역까지 안내를 시작할 수 있다.
// 역이 어디 있는지 모르면 위쪽의 찾기 단추로 이름을 넣어 그 역으로 간다.
@Composable
fun NetworkMapScreen(
    model: AppModel,
    // 지금 정해 둔 출발역 (지도에서 강조)
    departure: String?,
    // 역을 출발역으로
    onSetDeparture: (String) -> Unit,
    // 그 역까지 안내 시작
    onStartTrip: (String) -> Unit,
    onBack: () -> Unit,
) {
    val p = LocalPalette.current
    val haptics = LocalHapticFeedback.current
    val pxPerDp = LocalDensity.current.density
    val map = remember { NetworkMap.shared }
    val view = rememberSaveable(saver = MapViewState.saver(map)) { MapViewState(map) }

    val zoomScope = rememberCoroutineScope()
    val pulse = remember { Animatable(1f) }
    LaunchedEffect(view.selected) {
        if (view.selected != null) {
            pulse.snapTo(0f)
            pulse.animateTo(1f, tween(450))
        }
    }

    // 이름표의 글씨. 테마의 줄 높이와 상관없이 한 줄이 늘 같은 높이를 차지하게 한다.
    val labelStyle = textStyle(TextSize.caption, FontWeight.Medium).copy(lineHeight = 1.25.em)
    val leadStyle = textStyle(TextSize.caption, FontWeight.Bold).copy(lineHeight = 1.25.em)
    // 이름표는 그리는 쪽에서 역마다 한 번만 재어 두므로 재는 쪽의 기억은 끈다.
    val measurer = rememberTextMeasurer(cacheSize = 0)
    val painter = remember(map, measurer, labelStyle, leadStyle) { MapPainter(map, measurer, labelStyle, leadStyle) }

    // 역 이름으로 찾는 화면을 올렸는지. 고르면 그 역을 가운데에 놓고 누른 것으로 한다.
    var searching by rememberSaveable { mutableStateOf(false) }
    if (searching) {
        BackHandler { searching = false }
        StationSearchScreen("역 찾기", "역 이름 또는 초성", model, onBack = { searching = false }) {
            searching = false
            view.show(it)
        }
        return
    }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        TopBar("노선도", onBack) { CircleIconButton(Icons.Search, "역 찾기", size = 42.dp) { searching = true } }
        LineChips(map, view)
        Box(Modifier.weight(1f).fillMaxWidth().clipToBounds()) {
            Canvas(
                Modifier
                    .fillMaxSize()
                    .onSizeChanged { view.resize(it.width / pxPerDp, it.height / pxPerDp, departure) }
                    .pointerInput(view) {
                        detectTransformGestures { centroid, pan, zoom, _ ->
                            view.transform(
                                (centroid.x - size.width / 2f) / density, (centroid.y - size.height / 2f) / density,
                                pan.x / density, pan.y / density, zoom,
                            )
                        }
                    }
                    .pointerInput(view) {
                        detectTapGestures(
                            onDoubleTap = { view.zoom(zoomScope, 2f, (it.x - size.width / 2f) / density, (it.y - size.height / 2f) / density) },
                            onTap = {
                                val previous = view.selected
                                view.tap((it.x - size.width / 2f) / density, (it.y - size.height / 2f) / density)
                                if (view.selected != null && view.selected != previous) {
                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                }
                            },
                        )
                    }
                    .semantics {
                        contentDescription =
                            "지하철 노선도. 끌어서 옮기고 두 손가락으로 벌려 확대합니다. 역 이름으로 찾으려면 위쪽의 역 찾기 단추를 쓰세요."
                    },
            ) {
                // 배율과 자리는 여기서 읽는다. 그래야 옮기거나 확대할 때 화면을 다시 짜지 않고 그림만 다시 그린다.
                painter.draw(this, p, view.scale, view.focusX, view.focusY, view.highlighted, view.selected, departure, pulse.value)
            }
            MapControls(view, departure, Modifier.align(Alignment.BottomEnd))
        }
        Box(Modifier.animateContentSize(tween(200))) {
            MapFooter(map, view, departure, onSetDeparture, onStartTrip)
        }
    }
}

// 노선도를 어디서 얼마나 크게 보고 있는지와, 강조한 노선·누른 역.
// 길이는 모두 dp로 다룬다 (iOS 쪽의 포인트와 같은 값을 쓴다).
private class MapViewState(
    private val map: NetworkMap,
    scale: Float = 0f,
    focusX: Float = 0f,
    focusY: Float = 0f,
    highlighted: String? = null,
    selected: String? = null,
) {
    // 노선도 좌표 1(이웃한 역 사이쯤)이 화면에서 몇 dp인지. 0이면 아직 처음 위치를 잡지 않은 것이다.
    var scale by mutableFloatStateOf(scale)
        private set

    // 화면 가운데에 놓인 곳 (노선도 좌표)
    var focusX by mutableFloatStateOf(focusX)
        private set
    var focusY by mutableFloatStateOf(focusY)
        private set

    // 강조해서 볼 노선 이름. 고르면 나머지 노선은 흐리게 그린다.
    var highlighted by mutableStateOf(highlighted)
        private set

    // 누른 역
    var selected by mutableStateOf(selected)

    // 지도를 그리는 칸의 크기 (dp)
    private var zoomJob: Job? = null
    private var width = 0f
    private var height = 0f

    // 지도를 그리는 칸의 크기가 정해지거나 바뀌었을 때. 처음이면 출발역을 가운데에 놓는다.
    fun resize(width: Float, height: Float, departure: String?) {
        this.width = width
        this.height = height
        if (scale == 0f && width > 0f && height > 0f) showDeparture(departure)
    }

    // 손가락으로 옮기고 벌린 만큼 따라간다. `ax`, `ay`는 손가락들의 가운데가 방금까지 있던 자리(칸의 가운데에서 잰 dp)이고,
    // `panX`, `panY`는 그 가운데가 움직인 거리다. 손가락 사이에 있던 곳이 손가락을 따라오게 한다.
    fun transform(ax: Float, ay: Float, panX: Float, panY: Float, zoom: Float) {
        zoomJob?.cancel()
        val old = scale
        if (old <= 0f) return
        val next = clamped(old * zoom)
        moveFocus(focusX + ax / old - (ax + panX) / next, focusY + ay / old - (ay + panY) / next)
        scale = next
    }

    // 배율을 `factor`배로 바꾼다. `ax`, `ay`(칸의 가운데에서 잰 dp)에 있던 곳이 제자리에 머문다.
    fun zoom(scope: CoroutineScope, factor: Float, ax: Float = 0f, ay: Float = 0f) {
        val old = scale
        if (old <= 0f) return
        zoomJob?.cancel()
        val x = focusX + ax / old
        val y = focusY + ay / old
        zoomJob = scope.launch {
            animate(old, clamped(old * factor), animationSpec = tween(220)) { value, _ ->
                moveFocus(x - ax / value, y - ay / value)
                scale = value
            }
        }
    }

    // 누른 자리(칸의 가운데에서 잰 dp)에서 가장 가까운 역을 고른다. 가까운 역이 없으면 고른 것을 푼다.
    fun tap(ax: Float, ay: Float) {
        zoomJob?.cancel()
        val scale = scale
        if (scale <= 0f) return
        val highlighted = highlighted
        val point = NetworkMap.Point((focusX + ax / scale).toDouble(), (focusY + ay / scale).toDouble())
        selected = map.nearestStop(point, (24f / scale).toDouble()) { isShown(it, scale, highlighted) }?.name
    }

    // 노선 하나만 또렷하게 보거나, 다시 눌러 모든 노선을 본다.
    fun toggle(line: String) {
        val isOn = highlighted == line
        highlighted = if (isOn) null else line
        // 강조한 노선에 없는 역을 눌러 둔 채로 두지 않는다.
        val stop = selected?.let(map::stop)
        if (stop != null && !isOn && !stop.serves(line)) selected = null
    }

    // 출발역을 가운데에 놓는다. 출발역이 없으면 2호선 원의 가운데(서울 도심)를 보여 준다.
    fun showDeparture(departure: String?) {
        zoomJob?.cancel()
        val point = departure?.let(map::stop)?.point
        focusX = point?.x?.toFloat() ?: 0f
        focusY = point?.y?.toFloat() ?: 0f
        scale = clamped(max(scale, START_SCALE))
    }

    // 이름으로 찾은 역을 가운데에 놓고 누른 것으로 한다.
    fun show(station: String) {
        // 노선마다 이름이 다른 환승역은 노선도에 적힌 이름으로 찾는다.
        val key = SubwayLine.transferKey(station)
        val stop = map.stop(station) ?: map.stops.firstOrNull { SubwayLine.transferKey(it.name) == key } ?: return
        zoomJob?.cancel()
        // 강조한 노선에 없는 역이면 강조를 풀어야 그 역의 점이 보인다.
        highlighted?.let { if (!stop.serves(it)) highlighted = null }
        focusX = stop.point.x.toFloat()
        focusY = stop.point.y.toFloat()
        // 멀리서 보던 중이면 역 이름이 읽힐 만큼 당긴다.
        scale = min(max(scale, START_SCALE), MAX_SCALE)
        selected = stop.name
    }

    fun showAll() {
        zoomJob?.cancel()
        val bounds = map.bounds
        focusX = (bounds.x + bounds.width / 2).toFloat()
        focusY = (bounds.y + bounds.height / 2).toFloat()
        scale = fitScale()
    }

    // 모든 역이 한 화면에 들어오는 배율
    private fun fitScale(): Float {
        val bounds = map.bounds
        if (bounds.width <= 0 || bounds.height <= 0 || width <= 0f || height <= 0f) return START_SCALE
        return (min(width / bounds.width, height / bounds.height) * 0.92).toFloat()
    }

    private fun clamped(scale: Float): Float = min(max(scale, fitScale() * 0.8f), MAX_SCALE)

    // 가운데가 역이 있는 범위를 벗어나지 않게 한다.
    private fun moveFocus(x: Float, y: Float) {
        val bounds = map.bounds
        focusX = min(max(x, bounds.x.toFloat()), (bounds.x + bounds.width).toFloat())
        focusY = min(max(y, bounds.y.toFloat()), (bounds.y + bounds.height).toFloat())
    }

    companion object {
        // 화면을 돌리거나 앱이 잠깐 내려갔다 와도 보던 자리를 잃지 않게 한다.
        fun saver(map: NetworkMap): Saver<MapViewState, Any> = listSaver(
            save = { listOf(it.scale, it.focusX, it.focusY, it.highlighted ?: "", it.selected ?: "") },
            restore = { saved ->
                MapViewState(
                    map,
                    scale = saved[0] as Float,
                    focusX = saved[1] as Float,
                    focusY = saved[2] as Float,
                    highlighted = (saved[3] as String).ifEmpty { null },
                    selected = (saved[4] as String).takeIf { map.stop(it) != null },
                )
            },
        )
    }
}

private fun NetworkMap.Stop.serves(line: String): Boolean {
    for (i in lines.indices) if (lines[i].name == line) return true
    return false
}

// 이 배율과 강조한 노선에서 역의 점을 그리는지. 누를 수 있는 역도 이것으로 정한다.
private fun isShown(stop: NetworkMap.Stop, scale: Float, highlighted: String?): Boolean {
    if (highlighted != null && !stop.serves(highlighted)) return false
    return scale >= if (stop.isTransfer || stop.isTerminal) MAIN_STOPS_SCALE else ALL_STOPS_SCALE
}

// 노선도를 그린다. 옮기거나 확대하는 동안 그림마다 새로 만들지 않도록,
// 좌표와 이름표 크기, 그리는 데 쓰는 칸들을 한 번 만들어 두고 되쓴다.
private class MapPainter(
    map: NetworkMap,
    private val measurer: TextMeasurer,
    private val labelStyle: TextStyle,
    private val leadStyle: TextStyle,
) {
    private val stops = map.stops
    private val tracks = map.tracks
    private val stopX = FloatArray(stops.size) { stops[it].point.x.toFloat() }
    private val stopY = FloatArray(stops.size) { stops[it].point.y.toFloat() }

    // 환승역이거나 종점인지
    private val isMain = BooleanArray(stops.size) { stops[it].isTransfer || stops[it].isTerminal }
    private val stopIndex = HashMap<String, Int>(stops.size * 2).apply { stops.forEachIndexed { i, stop -> put(stop.name, i) } }
    private val trackIndex = HashMap<String, Int>().apply { tracks.forEachIndexed { i, track -> put(track.line.name, i) } }

    // 역마다 그 역의 첫 노선이 `tracks`의 몇 번째인지
    private val firstTrack = IntArray(stops.size) { stops[it].lines.firstOrNull()?.let { line -> trackIndex[line.name] } ?: 0 }

    // 노선마다 곧은 토막의 양 끝(노선도 좌표)을 x1, y1, x2, y2 순서로 늘어놓은 것. 꺾이는 구간은 토막 여럿으로 나뉜다.
    private val segments = tracks.map { track ->
        track.segments.flatMap { segment ->
            segment.points.zipWithNext().flatMap { (p, q) -> listOf(p.x.toFloat(), p.y.toFloat(), q.x.toFloat(), q.y.toFloat()) }
        }.toFloatArray()
    }

    // 토막마다 옆으로 비킬 칸 수. 같은 구간을 지나는 노선끼리 나란히 보이게 하는 데 쓴다.
    private val shifts = tracks.map { track ->
        track.segments.flatMap { segment ->
            val shift = if (segment.of > 1) segment.slot - (segment.of - 1) / 2f else 0f
            List(segment.points.size - 1) { shift }
        }.toFloatArray()
    }

    private val path = Path()

    // 이번 그림에 점을 찍을 역: `stops`의 몇 번째인지, 화면의 자리, 점의 반지름, 눌렀거나 출발역인지
    private val shownStop = IntArray(stops.size)
    private val shownX = FloatArray(stops.size)
    private val shownY = FloatArray(stops.size)
    private val shownRadius = FloatArray(stops.size)
    private val shownLead = BooleanArray(stops.size)
    private var shownCount = 0

    // 이번 그림에 놓은 이름표의 네모 (왼쪽, 위, 오른쪽, 아래)
    private val placed = FloatArray(stops.size * 4)
    private var placedCount = 0

    // 한 번 잰 이름표
    private val labels = HashMap<String, TextLayoutResult>()
    private val leadLabels = HashMap<String, TextLayoutResult>()

    // 테마나 화면 모드가 바뀌면 노선 색을 다시 만든다.
    private var palette: Palette? = null
    private var trackColors: List<Color> = emptyList()

    fun draw(
        scope: DrawScope,
        palette: Palette,
        scale: Float,
        focusX: Float,
        focusY: Float,
        highlighted: String?,
        selected: String?,
        departure: String?,
        pulse: Float,
    ) = with(scope) {
        if (scale <= 0f) return@with
        if (this@MapPainter.palette !== palette) {
            this@MapPainter.palette = palette
            trackColors = tracks.map { palette.lineColor(it.line) }
        }
        val d = density
        // 노선도 좌표 1이 몇 픽셀인지
        val s = scale * d
        val cx = size.width / 2f
        val cy = size.height / 2f
        // 칸 밖으로 조금 나간 것까지는 그린다.
        val margin = 30f * d
        val right = size.width + margin
        val bottom = size.height + margin
        // 전체를 한 화면에 볼 때는 역이 촘촘하므로 선과 점을 가늘게 해서 뭉치지 않게 한다.
        val lineWidth = min(max(scale * 0.16f, 1.2f), 6.5f) * d

        // 노선. 강조한 노선이 있으면 나머지를 먼저 흐리게 깔고 그 위에 그린다.
        val stroke = Stroke(lineWidth, cap = StrokeCap.Round)
        val step = lineWidth + d
        val highlightedTrack = if (highlighted == null) -1 else trackIndex[highlighted] ?: -1
        for (pass in 0..1) {
            for (t in tracks.indices) {
                val isOn = highlighted == null || t == highlightedTrack
                if (if (highlighted == null) pass != 0 else (pass == 1) != isOn) continue
                val ends = segments[t]
                val shift = shifts[t]
                path.rewind()
                var any = false
                for (k in shift.indices) {
                    var x1 = cx + (ends[k * 4] - focusX) * s
                    var y1 = cy + (ends[k * 4 + 1] - focusY) * s
                    var x2 = cx + (ends[k * 4 + 2] - focusX) * s
                    var y2 = cy + (ends[k * 4 + 3] - focusY) * s
                    if (max(x1, x2) < -margin || min(x1, x2) > right || max(y1, y2) < -margin || min(y1, y2) > bottom) continue
                    if (shift[k] != 0f) {
                        // 같은 구간을 지나는 노선끼리 나란히 보이도록 옆으로 비킨다.
                        val dx = x2 - x1
                        val dy = y2 - y1
                        val length = max(hypot(dx, dy), 0.001f)
                        val ox = -dy / length * shift[k] * step
                        val oy = dx / length * shift[k] * step
                        x1 += ox; y1 += oy; x2 += ox; y2 += oy
                    }
                    path.moveTo(x1, y1)
                    path.lineTo(x2, y2)
                    any = true
                }
                if (any) drawPath(path, trackColors[t], alpha = if (isOn) 1f else 0.16f, style = stroke)
            }
        }

        // 역. 눌렀거나 출발역인 곳을 먼저 놓아 이름표가 밀리지 않게 한다.
        val base = min(max(scale * 0.11f, 1.1f), 4.5f) * d
        val transferExtra = min(1.5f * d, base * 0.5f)
        val selectedIndex = selected?.let { stopIndex[it] } ?: -1
        val departureIndex = departure?.let { stopIndex[it] } ?: -1
        shownCount = 0
        for (pick in 0 until stops.size + 2) {
            val i: Int
            val lead: Boolean
            when (pick) {
                0 -> { i = selectedIndex; lead = true }
                // 누른 역이 출발역이면 한 번만 놓는다.
                1 -> { i = if (departureIndex == selectedIndex) -1 else departureIndex; lead = true }
                else -> { i = pick - 2; lead = false }
            }
            if (i < 0) continue
            if (!lead) {
                if (i == selectedIndex || i == departureIndex) continue
                if (scale < (if (isMain[i]) MAIN_STOPS_SCALE else ALL_STOPS_SCALE)) continue
                if (highlighted != null && !stops[i].serves(highlighted)) continue
            }
            val x = cx + (stopX[i] - focusX) * s
            val y = cy + (stopY[i] - focusY) * s
            if (x < -margin || x >= right || y < -margin || y >= bottom) continue
            shownStop[shownCount] = i
            shownX[shownCount] = x
            shownY[shownCount] = y
            shownRadius[shownCount] = if (stops[i].isTransfer) base + transferExtra else base
            shownLead[shownCount] = lead
            shownCount++
        }

        val thin = Stroke(min(1.6f * d, base * 0.6f))
        val thick = Stroke(min(1.8f * d, base * 0.6f))
        val ring = Stroke(2.5f * d)
        for (k in 0 until shownCount) {
            val i = shownStop[k]
            val stop = stops[i]
            val center = Offset(shownX[k], shownY[k])
            val radius = shownRadius[k]
            val isSelected = i == selectedIndex
            val lineColor = when {
                stop.isTransfer || isSelected -> palette.ink
                highlighted != null && highlightedTrack >= 0 && stop.serves(highlighted) -> trackColors[highlightedTrack]
                else -> trackColors[firstTrack[i]]
            }
            drawCircle(if (isSelected) palette.ink else palette.canvas, radius, center)
            drawCircle(lineColor, radius, center, style = if (stop.isTransfer) thick else thin)
            if (isSelected && pulse < 1f) {
                val color = trackColors[if (highlightedTrack >= 0 && highlighted != null && stop.serves(highlighted)) highlightedTrack else firstTrack[i]]
                drawCircle(color.copy(alpha = 1f - pulse), radius + 18f * d * pulse, center, style = ring)
            }
            if (i == departureIndex) drawCircle(palette.tint, radius + 4f * d, center, style = ring)
        }

        // 이름표. 먼저 놓인 이름표나 다른 역의 점과 겹치면 다른 자리를 찾아보고, 없으면 적지 않는다.
        val plate = palette.canvas.copy(alpha = 0.82f)
        val corner = CornerRadius(4f * d)
        val padX = 4f * d
        val padY = 1.5f * d
        placedCount = 0
        for (k in 0 until shownCount) {
            val i = shownStop[k]
            val lead = shownLead[k]
            if (!lead && !isMain[i] && scale < ALL_LABELS_SCALE) continue
            val name = stops[i].name
            val text = (if (lead) leadLabels else labels).getOrPut(name) {
                measurer.measure(name, if (lead) leadStyle else labelStyle, softWrap = false, maxLines = 1)
            }
            val w = text.size.width + padX * 2
            val h = text.size.height + padY * 2
            val gap = shownRadius[k] + (if (i == departureIndex) 7f else 3f) * d
            val x = shownX[k]
            val y = shownY[k]
            // 오른쪽, 왼쪽, 아래, 위 순서로 빈자리를 찾는다.
            var left = 0f
            var top = 0f
            var found = false
            for (side in 0..3) {
                when (side) {
                    0 -> { left = x + gap; top = y - h / 2 }
                    1 -> { left = x - gap - w; top = y - h / 2 }
                    2 -> { left = x - w / 2; top = y + gap }
                    else -> { left = x - w / 2; top = y - gap - h }
                }
                if (isFree(left, top, left + w, top + h, k, d)) {
                    found = true
                    break
                }
            }
            if (!found) {
                // 눌렀거나 출발역인 곳은 겹치더라도 오른쪽에 적는다.
                if (!lead) continue
                left = x + gap
                top = y - h / 2
            }
            placed[placedCount * 4] = left
            placed[placedCount * 4 + 1] = top
            placed[placedCount * 4 + 2] = left + w
            placed[placedCount * 4 + 3] = top + h
            placedCount++
            drawRoundRect(plate, Offset(left, top), Size(w, h), corner)
            drawText(text, palette.ink, Offset(left + padX, top + padY))
        }
    }

    // 이 네모가 먼저 놓인 이름표나 다른 역(`self`번째가 아닌 역)의 점과 겹치지 않는지
    private fun isFree(left: Float, top: Float, right: Float, bottom: Float, self: Int, d: Float): Boolean {
        for (n in 0 until placedCount) {
            val o = n * 4
            if (left < placed[o + 2] && placed[o] < right && top < placed[o + 3] && placed[o + 1] < bottom) return false
        }
        for (j in 0 until shownCount) {
            if (j == self) continue
            val reach = shownRadius[j] + d
            val x = shownX[j]
            val y = shownY[j]
            if (left < x + reach && x - reach < right && top < y + reach && y - reach < bottom) return false
        }
        return true
    }
}

// 이 화면에서만 쓰는 아이콘. 모양은 Material Icons(Apache License 2.0)의 것이다.
private object MapIcons {
    private fun icon(name: String, path: String): ImageVector =
        ImageVector.Builder(name = name, defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
            .addPath(pathData = PathParser().parsePathString(path).toNodes(), fill = SolidColor(Color.Black))
            .build()

    val Scope = icon(
        "scope",
        "M12,8c-2.21,0 -4,1.79 -4,4s1.79,4 4,4 4,-1.79 4,-4 -1.79,-4 -4,-4zM20.94,11c-0.46,-4.17 -3.77,-7.48 -7.94,-7.94L13,1h-2v2.06C6.83,3.52 3.52,6.83 3.06,11L1,11v2h2.06c0.46,4.17 3.77,7.48 7.94,7.94L11,23h2v-2.06c4.17,-0.46 7.48,-3.77 7.94,-7.94L23,13v-2h-2.06zM12,19c-3.87,0 -7,-3.13 -7,-7s3.13,-7 7,-7 7,3.13 7,7 -3.13,7 -7,7z",
    )

    // 왼쪽 위와 오른쪽 아래로 벌어지는 화살표 (Material의 것을 좌우로 뒤집었다)
    val Expand = icon("expand", "M3,11V3h8L7.71,6.29l10,10L21,13v8h-8l3.29,-3.29 -10,-10z")
}

// 지도 오른쪽 아래의 단추들: 확대, 축소, 출발역 보기, 전체 보기
@Composable
private fun MapControls(view: MapViewState, departure: String?, modifier: Modifier = Modifier) {
    val zoomScope = rememberCoroutineScope()
    val p = LocalPalette.current
    Column(
        modifier
            .padding(end = 12.dp, bottom = 12.dp)
            .clip(CircleShape)
            .background(p.canvas.copy(alpha = 0.9f))
            .border(1.dp, p.hairline, CircleShape)
            .padding(4.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        CircleIconButton(Icons.Add, "확대", size = 44.dp) { view.zoom(zoomScope, 1.6f) }
        CircleIconButton(Icons.Remove, "축소", size = 44.dp) { view.zoom(zoomScope, 1 / 1.6f) }
        CircleIconButton(MapIcons.Scope, if (departure == null) "서울 가운데 보기" else "출발역 보기", size = 44.dp) { view.showDeparture(departure) }
        CircleIconButton(MapIcons.Expand, "전체 보기", size = 44.dp) { view.showAll() }
    }
}

// 노선을 고르는 알약들. 하나를 누르면 그 노선만 또렷하게 보이고, 다시 누르면 모든 노선이 보인다.
@Composable
private fun LineChips(map: NetworkMap, view: MapViewState) {
    val p = LocalPalette.current
    val highlighted = view.highlighted
    Column(Modifier.fillMaxWidth().background(p.canvas)) {
        Row(
            Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 9.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            for (track in map.tracks) {
                val line = track.line
                val isOn = highlighted == line.name
                Box(
                    Modifier
                        .alpha(if (highlighted == null || isOn) 1f else 0.35f)
                        .clip(CircleShape)
                        .background(rgb(line.hex))
                        .then(if (isOn) Modifier.border(2.5.dp, p.ink, CircleShape) else Modifier)
                        .clickable(
                            role = Role.Button,
                            onClickLabel = if (isOn) "모든 노선 보기" else "이 노선만 또렷하게 보기",
                        ) { view.toggle(line.name) }
                        .semantics { selected = isOn }
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                ) {
                    Label(line.name, TextSize.footnote, FontWeight.SemiBold, if (line.darkTextOnBadge) Color.Black else Color.White, maxLines = 1)
                }
            }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(p.hairline))
    }
}

// 지도 아래: 누른 역이 있으면 그 역으로 할 수 있는 일을, 없으면 안내 글을 보인다.
@Composable
private fun MapFooter(
    map: NetworkMap,
    view: MapViewState,
    departure: String?,
    onSetDeparture: (String) -> Unit,
    onStartTrip: (String) -> Unit,
) {
    val p = LocalPalette.current
    val stop = view.selected?.let(map::stop)
    if (stop == null) {
        // 한 번 읽으면 되는 글이라 닫을 수 있고, 닫으면 다시 보이지 않는다.
        val prefs = LocalContext.current.getSharedPreferences("station", Context.MODE_PRIVATE)
        var closed by remember { mutableStateOf(prefs.getBoolean("mapNoteClosed", false)) }
        if (closed) return
        Row(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 16.dp, top = 8.dp, bottom = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Note(
                "역을 누르면 출발역으로 정하거나 그 역까지 안내를 시작할 수 있습니다. 보기 쉽게 다시 놓은 노선도라 역의 위치와 거리는 실제와 다릅니다.",
                Modifier.weight(1f),
            )
            CircleIconButton(Icons.Close, "안내 닫기", size = 32.dp) {
                closed = true
                prefs.edit().putBoolean("mapNoteClosed", true).apply()
            }
        }
        return
    }
    val name = stop.name
    val isDeparture = name == departure
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 8.dp)
            .card(outlined = false)
            .border(1.dp, p.hairline, RoundedCornerShape(p.radiusLarge))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Label(name, TextSize.title3, p.displayWeight, modifier = Modifier.weight(1f, fill = false), maxLines = 1)
                for (line in stop.lines) LineBadge(line, compact = true)
            }
            CircleIconButton(Icons.Close, "닫기", size = 32.dp) { view.selected = null }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PillButton(if (isDeparture) "지금 출발역" else "출발역으로", enabled = !isDeparture) { onSetDeparture(name) }
            PillButton("여기까지 안내", primary = true, enabled = !isDeparture) { onStartTrip(name) }
        }
    }
}
