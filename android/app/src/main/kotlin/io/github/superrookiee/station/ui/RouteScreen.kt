package io.github.superrookiee.station.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.RouteState
import io.github.superrookiee.station.model.Boarding
import io.github.superrookiee.station.model.Candidate
import io.github.superrookiee.station.model.Express
import io.github.superrookiee.station.model.FastTransfer
import io.github.superrookiee.station.model.Leg
import io.github.superrookiee.station.model.RouteOption
import io.github.superrookiee.station.model.RoutePlanner
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.service.TrainServiceError
import java.time.Instant
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay

// 승차역으로 오는 열차를 얼마나 자주 다시 묻는지(밀리초). 하루 조회 한도가 있어 아껴 쓴다.
private const val REFRESH_MILLIS = 30_000L

// 승차역으로 오는 열차 목록의 상태
private sealed interface Incoming {
    data object Loading : Incoming
    data class Loaded(val candidates: List<Candidate>, val at: Instant) : Incoming
    data class Failed(val message: String) : Incoming
}

// 고른 경로와, 처음 탈 역으로 오고 있는 열차를 보여 주는 화면.
@Composable
fun RouteScreen(model: AppModel, state: RouteState) {
    val p = LocalPalette.current
    val option = state.option
    val first = option.legs.first()

    // 화면이 보이는 동안에만 열차 위치를 받아 온다.
    var incoming by remember(first) { mutableStateOf<Incoming>(Incoming.Loading) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(first, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                try {
                    incoming = Incoming.Loaded(Boarding.candidates(model.service.trains(first.line), first), Instant.now())
                } catch (error: CancellationException) {
                    throw error
                } catch (error: TrainServiceError) {
                    incoming = Incoming.Failed(error.message ?: "열차 정보를 받아오지 못했습니다.")
                    // 한도를 넘었거나 키가 틀렸으면 다시 물어도 소용없다.
                    if (error is TrainServiceError.QuotaExceeded || error is TrainServiceError.InvalidKey) return@repeatOnLifecycle
                }
                delay(REFRESH_MILLIS)
            }
        }
    }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        TopBar("${state.from} → ${state.to}", onBack = model::endTrip)
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 32.dp)) {
            if (state.options.size > 1) {
                item(key = "kinds") {
                    Row(Modifier.fillMaxWidth().padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (choice in state.options) {
                            KindPill(choice, selected = choice.kind == state.kind, Modifier.weight(1f)) { model.chooseRoute(choice.kind) }
                        }
                    }
                }
            }

            // 얼마나 걸리는지. 이 화면의 색 판이다.
            item(key = "summary") {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(p.radiusLarge)).background(p.blockArrival).padding(20.dp)) {
                    Eyebrow("예상 소요 시간", color = p.onBlock)
                    Spacer(Modifier.height(4.dp))
                    Label("약 ${minutes(option.seconds)}분", TextSize.title2 * 1.5f, p.displayWeight, p.onBlock)
                    Spacer(Modifier.height(6.dp))
                    val stops = option.legs.sumOf { it.stops }
                    val via = state.via?.let { " · $it 경유" } ?: ""
                    Label(
                        (if (option.transfers == 0) "환승 없음" else "환승 ${option.transfers}번") + " · ${stops}정거장$via",
                        TextSize.subheadline, color = p.onBlock,
                    )
                    Spacer(Modifier.height(2.dp))
                    Label("열차를 기다리는 시간은 들어 있지 않습니다.", TextSize.caption, color = p.onBlock)
                }
            }

            item(key = "incoming") {
                SectionTitle("${first.boardName}역으로 오는 열차", Modifier.padding(start = 16.dp, top = 26.dp, bottom = 10.dp).semantics { heading() })
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(p.radiusLarge)).background(p.row)) {
                    IncomingTrains(incoming, first)
                }
                (incoming as? Incoming.Loaded)?.let {
                    Label(
                        "${clock.format(it.at.atZone(java.time.ZoneId.systemDefault()))}에 받은 위치입니다. 30초마다 다시 받습니다.",
                        TextSize.caption,
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp),
                    )
                }
            }

            item(key = "legs") {
                SectionTitle("경로", Modifier.padding(start = 16.dp, top = 26.dp, bottom = 10.dp).semantics { heading() })
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(p.radiusLarge)).background(p.row)) {
                    option.legs.forEachIndexed { i, leg ->
                        LegRow(leg)
                        option.legs.getOrNull(i + 1)?.let { next ->
                            HorizontalDivider(Modifier.padding(start = 16.dp), color = p.hairline)
                            TransferRow(leg, next)
                            HorizontalDivider(Modifier.padding(start = 16.dp), color = p.hairline)
                        }
                    }
                }
            }
        }
    }
}

private val clock = DateTimeFormatter.ofPattern("H:mm:ss")

// "3호선으로", "공항철도로"처럼 받침에 맞는 조사를 붙인다. 한글로 끝나지 않는 이름(GTX-A)은 "로"를 쓴다.
private fun toward(name: String): String {
    val last = name.lastOrNull() ?: return name
    if (last !in '\uAC00'..'\uD7A3') return name + "로"
    val tail = (last.code - 0xAC00) % 28
    // 받침이 없거나 ㄹ 받침이면 "로"
    return name + if (tail == 0 || tail == 8) "로" else "으로"
}

private fun minutes(seconds: Double): Int = (seconds / 60).roundToInt().coerceAtLeast(1)

@Composable
private fun KindPill(option: RouteOption, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val p = LocalPalette.current
    Column(
        modifier
            .clip(RoundedCornerShape(p.radiusLarge))
            .background(if (selected) p.ink else p.surfaceSoft)
            .clickable(role = Role.Tab, onClick = onClick)
            .semantics { this.selected = selected }
            .padding(horizontal = 14.dp, vertical = 10.dp),
    ) {
        val color = if (selected) p.onInk else p.ink
        Label(option.kind.title, TextSize.footnote, FontWeight.Medium, color, maxLines = 1)
        Label("약 ${minutes(option.seconds)}분 · 환승 ${option.transfers}번", TextSize.caption, color = color, maxLines = 1)
    }
}

@Composable
private fun IncomingTrains(incoming: Incoming, leg: Leg) {
    val p = LocalPalette.current
    when (incoming) {
        Incoming.Loading -> Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            CircularProgressIndicator(Modifier.size(18.dp), color = p.ink, strokeWidth = 2.dp)
            Spacer(Modifier.width(12.dp))
            Label("열차 위치를 받는 중입니다", TextSize.subheadline)
        }
        is Incoming.Failed -> Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Warning, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(12.dp))
            Label(incoming.message, TextSize.subheadline)
        }
        is Incoming.Loaded -> if (incoming.candidates.isEmpty()) {
            Label(
                "지금 ${toward(leg.line.label(leg.increasing, leg.board))} 오고 있는 열차가 없습니다.",
                TextSize.subheadline,
                modifier = Modifier.padding(16.dp),
            )
        } else {
            // 먼저 올 세 대만 보인다.
            incoming.candidates.take(3).forEachIndexed { i, candidate ->
                if (i > 0) HorizontalDivider(Modifier.padding(start = 16.dp), color = p.hairline)
                CandidateRow(candidate, leg)
            }
        }
    }
}

@Composable
private fun CandidateRow(candidate: Candidate, leg: Leg) {
    val p = LocalPalette.current
    val train = candidate.train
    val where = when {
        candidate.stops > 0 -> "${candidate.stops}정거장 전 · ${leg.line.stations[train.stationIndex]}"
        train.status == Train.Status.ARRIVED -> "승차역 도착"
        else -> "승차역 진입 중"
    }
    // 승차역까지 남은 시간은 역 사이 운행 시간으로 어림한 값이다.
    val eta = if (candidate.stops > 0) "약 ${minutes(leg.line.seconds(train.stationIndex, leg.board, leg.increasing, train))}분" else "곧"
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Label("${train.terminus}행", TextSize.body, FontWeight.SemiBold, maxLines = 1)
                if (train.isExpress) Tag(if (train.isLimited) "특급" else "급행")
                if (train.isLast) Tag("막차")
                if (candidate.express == Express.Stop.UNCERTAIN || candidate.express == Express.Stop.UNKNOWN) Tag("정차 확인")
            }
            Spacer(Modifier.height(2.dp))
            Label(where, TextSize.footnote, maxLines = 1)
        }
        Spacer(Modifier.width(12.dp))
        Label(eta, TextSize.title3, p.displayWeight, maxLines = 1)
    }
}

// 열차 이름 옆에 붙는 작은 꼬리표
@Composable
private fun Tag(text: String) {
    val p = LocalPalette.current
    Box(Modifier.border(1.dp, p.ink, CircleShape).padding(horizontal = 7.dp, vertical = 1.dp)) {
        Label(text, TextSize.caption2, FontWeight.Medium, maxLines = 1)
    }
}

@Composable
private fun LegRow(leg: Leg) {
    Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
        LineBadge(leg.line)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Label("${leg.boardName} → ${leg.destName}", TextSize.body, FontWeight.SemiBold)
            Spacer(Modifier.height(2.dp))
            Label(
                "${leg.line.label(leg.increasing, leg.board)} · ${leg.stops}정거장 · 약 ${minutes(leg.line.secondsAlong(leg.path))}분",
                TextSize.footnote,
            )
        }
    }
}

@Composable
private fun TransferRow(leg: Leg, next: Leg) {
    val door = FastTransfer.door(leg, next)
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
        Label(
            "${leg.destName}에서 ${toward(next.line.name)} 환승 · 약 ${minutes(RoutePlanner.transferSeconds(leg, next))}분",
            TextSize.subheadline, FontWeight.Medium,
        )
        if (door != null) {
            Spacer(Modifier.height(2.dp))
            Label("빠른 환승: ${FastTransfer.describe(door)}", TextSize.footnote)
        }
    }
}
