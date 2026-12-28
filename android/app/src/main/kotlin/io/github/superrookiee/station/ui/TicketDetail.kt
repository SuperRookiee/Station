package io.github.superrookiee.station.ui

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.RoutePlanner

// 꺼낸 승차권 아래에 펼치는 상세: 어느 경로로 갈지 고르고, 타는 구간을 보고, 간편 알림을 켠다.
// 승차권에는 버튼을 올리지 않으므로, 떠나기 전에 정할 것은 모두 여기에 모은다.
@Composable
fun TicketDetail(model: AppModel, route: FavoriteRoute, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    // 이 승차권으로 고를 수 있는 경로들. 경로 찾기는 가볍지 않아서 승차권을 꺼낼 때 한 번만 한다.
    val options = remember(route.id, route.from, route.to, route.via) { RoutePlanner.options(route.from, route.to, route.via) }
    val chosen = model.previewRoute(route)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        // 고를 것이 하나뿐이어도 어떤 기준의 경로인지 보이게 그대로 적는다.
        if (options.isNotEmpty()) {
            Section("경로") {
                options.forEachIndexed { index, option ->
                    if (index > 0) Rule()
                    val on = option.kind == chosen?.kind
                    Row(
                        Modifier
                            .fillMaxWidth()
                            // 경로 기준은 앱 전체의 설정이라, 여기서 고르면 다른 승차권에도 같은 기준이 쓰인다.
                            .pressClickable(wash = p.ink, onClickLabel = "이 경로로 고르기") { model.settings.routePreference = option.kind }
                            .semantics(mergeDescendants = true) { selected = on }
                            .padding(horizontal = 16.dp, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Label(option.kind.title, TextSize.subheadline, FontWeight.SemiBold)
                            Label("약 ${option.minutes}분 · ${option.transferText}", TextSize.footnote)
                        }
                        Icon(if (on) Icons.CheckCircle else Icons.Circle, contentDescription = null, tint = p.ink, modifier = Modifier.size(24.dp))
                    }
                }
            }
        }

        if (chosen != null) {
            Section("타는 구간") {
                chosen.legs.forEachIndexed { index, leg ->
                    if (index > 0) Rule()
                    Row(
                        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        LineBadge(leg.line)
                        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Label("${leg.boardName} → ${leg.destName}", TextSize.subheadline, FontWeight.SemiBold)
                            val minutes = maxOf(1, Math.round(leg.arrivalSeconds(leg.stops) / 60).toInt())
                            Label(
                                "${leg.stops}개 역 · 약 ${minutes}분" + if (index < chosen.legs.lastIndex) " · ${leg.destName}에서 환승" else "",
                                TextSize.footnote,
                            )
                        }
                    }
                }
            }
        } else {
            Label(
                "이 경로는 찾지 못했습니다. 편집에서 역을 바꿔 보세요.", TextSize.subheadline,
                modifier = Modifier.fillMaxWidth().card().padding(16.dp),
            )
        }

        Column(Modifier.animateContentSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth().card().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Label("간편 알림", TextSize.subheadline, FontWeight.Medium, modifier = Modifier.weight(1f))
                AppSwitch(model.simpleNextTrip, { model.simpleNextTrip = it })
            }
            if (model.simpleNextTrip) {
                FinePrint("열차를 조회하지 않습니다. 탑승 후 ‘지금 출발’을 누르면 역간 운행 시간으로 알립니다.", Modifier.padding(horizontal = 4.dp))
            }
        }
    }
}

@Composable
private fun Rule() {
    Box(Modifier.padding(horizontal = 16.dp).fillMaxWidth().height(1.dp).background(LocalPalette.current.hairline))
}

// 작은 제목을 단 칸 하나
@Composable
private fun Section(title: String, rows: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().card().padding(bottom = 4.dp)) {
        Eyebrow(title, Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 2.dp))
        rows()
    }
}
