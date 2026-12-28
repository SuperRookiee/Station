package io.github.superrookiee.station.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.animation.core.tween
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.RouteOption
import io.github.superrookiee.station.model.RoutePlanner

// 꺼낸 승차권 아래에 펼치는 상세: 어느 경로로 갈지 고르고, 타는 구간을 보고, 간편 알림을 켠다.
// 승차권에는 버튼을 올리지 않으므로, 떠나기 전에 정할 것은 모두 여기에 모은다.
@Composable
fun TicketDetail(model: AppModel, route: FavoriteRoute, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    // 이 승차권으로 고를 수 있는 경로들. 경로 찾기는 가볍지 않아서 승차권을 꺼낼 때 한 번만 한다.
    val options = remember(route.id, route.from, route.to, route.via) { RoutePlanner.options(route.from, route.to, route.via) }
    val chosen = model.previewRoute(route)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (options.size > 1) {
            RouteChoices(options, chosen?.kind) { model.chooseFavoriteRoute(route, it) }
        }

        val first = chosen?.legs?.firstOrNull()
        if (first != null) {
            var expanded by remember(route.id) { mutableStateOf(false) }
            val rotation by animateFloatAsState(if (expanded) -90f else 90f, label = "구간 상세")
            Column(Modifier.fillMaxWidth().animateContentSize()) {
                Row(
                    Modifier.fillMaxWidth()
                        .pressClickable(p.ink) { expanded = !expanded }
                        .semantics(mergeDescendants = true) { stateDescription = if (expanded) "펼쳐짐" else "접힘" }
                        .padding(horizontal = 16.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    LineBadge(first.line)
                    Label(first.line.label(first.increasing, first.board), TextSize.subheadline, FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Label("구간 상세", TextSize.footnote)
                    Box(Modifier.rotate(rotation)) { Chevron() }
                }
                if (expanded) {
                    chosen.legs.forEachIndexed { index, leg ->
                        Rule()
                        Row(
                            Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            LineBadge(leg.line)
                            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                val transfer = if (index < chosen.legs.lastIndex) " 환승" else ""
                                Label("${leg.boardName} → ${leg.destName}$transfer", TextSize.subheadline, FontWeight.SemiBold)
                                val minutes = maxOf(1, Math.round(leg.arrivalSeconds(leg.stops) / 60).toInt())
                                Label("${leg.stops}개 역 · 약 ${minutes}분", TextSize.footnote)
                            }
                        }
                    }
                }
            }
            Rule()
        } else {
            Label(
                "이 경로는 찾지 못했습니다. 편집에서 역을 바꿔 보세요.", TextSize.subheadline,
                modifier = Modifier.fillMaxWidth().card().padding(16.dp),
            )
        }

        Column(Modifier.animateContentSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Label("간편 알림", TextSize.subheadline, FontWeight.Medium, modifier = Modifier.weight(1f))
                AppSwitch(model.simpleNextTrip, { model.simpleNextTrip = it })
            }
            if (model.simpleNextTrip) {
                FinePrint("실시간 조회 없이 예상 시간에 알립니다. 탑승 후 ‘지금 출발’을 누르세요.", Modifier.padding(horizontal = 4.dp))
            }
        }
    }
}

@Composable
private fun Rule() {
    Box(Modifier.padding(horizontal = 16.dp).fillMaxWidth().height(1.dp).background(LocalPalette.current.hairline))
}

// 경로 기준을 고르는 탭. 카드 상세와 안내 화면이 함께 쓴다.
// 따로 떨어진 단추 두 개가 아니라 한 띠 안의 칸으로 두어, 둘 중 하나를 고르는 것임이 보이고 자리도 덜 차지한다.
@Composable
fun RouteChoices(options: List<RouteOption>, selected: RouteOption.Kind?, choose: (RouteOption.Kind) -> Unit) {
    val track = Modifier.fillMaxWidth().clip(RoundedCornerShape(17.dp)).background(LocalPalette.current.surfaceSoft).padding(3.dp)
    if (LocalDensity.current.fontScale > 1.35f) {
        Column(track) {
            options.forEach { RouteChoice(it, it.kind == selected, Modifier.fillMaxWidth(), choose) }
        }
    } else {
        Row(track) {
            options.forEach { RouteChoice(it, it.kind == selected, Modifier.weight(1f), choose) }
        }
    }
}

@Composable
private fun RouteChoice(option: RouteOption, on: Boolean, modifier: Modifier, choose: (RouteOption.Kind) -> Unit) {
    val p = LocalPalette.current
    val ink = if (on) p.onInk else p.ink
    val fill by animateColorAsState(if (on) p.ink else Color.Transparent, tween(200), label = "경로 탭")
    Column(
        modifier.clip(RoundedCornerShape(14.dp)).background(fill)
            .pressClickable(ink, onClickLabel = option.kind.title) { choose(option.kind) }
            .semantics(mergeDescendants = true) { selected = on }
            .padding(horizontal = 8.dp, vertical = 7.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(1.dp),
    ) {
        // 비교하는 것은 시간과 환승 횟수다. 경로의 종류는 그 아래에 작게 적는다.
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Label("${option.minutes}분", TextSize.body, FontWeight.Bold, ink, Modifier.alignByBaseline())
            Label(option.transferText, TextSize.footnote, FontWeight.Medium, ink, Modifier.alignByBaseline())
        }
        Label(option.kind.shortTitle, TextSize.caption2, color = ink)
    }
}
