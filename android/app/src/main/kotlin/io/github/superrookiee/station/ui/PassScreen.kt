package io.github.superrookiee.station.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.zIndex
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.Screen
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

// 내 경로: 지금까지의 탑승 기록과 즐겨찾기 경로를 모아 둔 화면.
// 둘 다 앱을 어떻게 맞출지가 아니라 내가 어디를 다니는지에 관한 것이라 설정에서 떼어 따로 둔다.
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PassScreen(model: AppModel, onBack: () -> Unit) {
    val p = LocalPalette.current
    CardScreen(bar = { TopBar("내 경로", onBack) }) {
        // 지금까지 이 앱으로 다닌 것을 한 장에 적은 승차권. 이 화면의 색 판이다.
        // 홈과 안내 화면의 승차권과 같은 모양에, 경로 대신 지나온 역과 도착·환승 횟수를 적는다.
        // 설정은 바로 아래 목록에서 보이므로 되풀이하지 않고, 열어 볼 때마다 조금씩 늘어나는 숫자를 둔다.
        val log = model.rideLog
        TicketCard(
            Modifier.padding(top = 8.dp),
            top = {
                Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        AppMark(34.dp)
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Eyebrow("탑승 기록", color = p.onBlock)
                            Label("스테이션", TextSize.title2, p.displayWeight, p.onBlock, maxLines = 1)
                        }
                        log.since?.let {
                            val day = remember(it) { Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("yyyy. MM. dd.")) }
                            Eyebrow("${day}부터", color = p.onBlock)
                        }
                    }
                    Column(Modifier.clearAndSetSemantics { contentDescription = "지나온 역 ${log.stations}역" }) {
                        Eyebrow("지나온 역", color = p.onBlock)
                        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            Label("%,d".format(log.stations), 34.sp, FontWeight.Bold, p.onBlock, maxLines = 1)
                            Label("역", TextSize.title3, p.detailWeight, p.onBlock, Modifier.padding(bottom = 5.dp))
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        TicketField("도착", "${"%,d".format(log.trips)}번", Modifier.weight(1f))
                        TicketField("환승", "${"%,d".format(log.transfers)}번", Modifier.weight(1f))
                        TicketField("탄 시간", log.durationText, Modifier.weight(1f))
                    }
                }
            },
            stub = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    // 탄 횟수가 늘 때마다 무늬가 바뀐다.
                    TicketBarcode("pass-${log.trips}", Modifier.weight(1f).height(34.dp))
                    Label(log.remark, TextSize.subheadline, FontWeight.SemiBold, p.onBlock, maxLines = 1)
                }
            },
        )

        GroupTitle("즐겨찾기 경로")
        // 줄을 끌어 순서를 바꾸므로 `CardRows`에 넣지 않고 줄을 직접 늘어놓는다. 줄마다 경로로 묶어야 옮겨진 뒤에도 끌던 손을 놓치지 않는다.
        val haptics = LocalHapticFeedback.current
        val favorites by rememberUpdatedState(model.favorites)
        // 끌고 있는 경로와, 제자리에서 끌려 나온 거리
        var dragging by remember { mutableStateOf<String?>(null) }
        var dragOffset by remember { mutableFloatStateOf(0f) }
        val heights = remember { mutableStateMapOf<String, Int>() }
        Column(Modifier.fillMaxWidth().card()) {
            model.favorites.forEachIndexed { index, route ->
                key(route.id) {
                    var menu by remember { mutableStateOf(false) }
                    val held = dragging == route.id
                    Box(
                        Modifier
                            .zIndex(if (held) 1f else 0f)
                            .onSizeChanged { heights[route.id] = it.height }
                            .graphicsLayer { translationY = if (held) dragOffset else 0f }
                            .then(if (held) Modifier.background(p.surfaceSoft) else Modifier),
                    ) {
                        if (index > 0 && !held) {
                            HorizontalDivider(Modifier.padding(start = CardMetrics.padding + 42.dp, end = CardMetrics.padding), color = p.hairline)
                        }
                        CardRow(
                            Modifier.combinedClickable(
                                role = Role.Button,
                                onLongClick = { menu = true },
                                onClick = { model.stack.add(Screen.FavoriteEdit(route.id)) },
                            ),
                        ) {
                            SettingLabel(
                                if (route.alarmSummary == null) Icons.Star else Icons.Clock, route.title, Modifier.weight(1f),
                                color = p.blockArrival, subtitle = route.detail,
                            )
                            Spacer(Modifier.width(8.dp))
                            Label("편집", weight = FontWeight.SemiBold)
                            if (model.favorites.size > 1) {
                                Spacer(Modifier.width(6.dp))
                                Icon(
                                    Icons.DragHandle, contentDescription = "끌어서 순서 바꾸기", tint = p.ink,
                                    modifier = Modifier
                                        .size(40.dp)
                                        .pointerInput(route.id) {
                                            detectDragGestures(
                                                onDragStart = {
                                                    dragging = route.id
                                                    dragOffset = 0f
                                                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                                },
                                                onDragEnd = { dragging = null; dragOffset = 0f },
                                                onDragCancel = { dragging = null; dragOffset = 0f },
                                            ) { change, amount ->
                                                change.consume()
                                                dragOffset += amount.y
                                                // 이웃한 줄의 절반을 넘어가면 자리를 바꾸고, 끌려 나온 거리에서 그 줄의 높이를 덜어 손가락 밑에 그대로 있게 한다.
                                                val at = favorites.indexOfFirst { it.id == route.id }
                                                val next = favorites.getOrNull(at + 1)
                                                val previous = favorites.getOrNull(at - 1)
                                                val nextHeight = next?.let { heights[it.id] } ?: 0
                                                val previousHeight = previous?.let { heights[it.id] } ?: 0
                                                if (next != null && nextHeight > 0 && dragOffset > nextHeight / 2f) {
                                                    model.moveFavorite(route, at + 1)
                                                    dragOffset -= nextHeight
                                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                } else if (previous != null && previousHeight > 0 && dragOffset < -previousHeight / 2f) {
                                                    model.moveFavorite(route, at - 1)
                                                    dragOffset += previousHeight
                                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                }
                                            }
                                        }
                                        .padding(8.dp),
                                )
                            }
                        }
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            if (index > 0) {
                                DropdownMenuItem(text = { Label("위로 옮기기") }, onClick = { menu = false; model.moveFavorite(route, index - 1) })
                            }
                            if (index < model.favorites.size - 1) {
                                DropdownMenuItem(text = { Label("아래로 옮기기") }, onClick = { menu = false; model.moveFavorite(route, index + 1) })
                            }
                            DropdownMenuItem(text = { Label("즐겨찾기에서 빼기") }, onClick = { menu = false; model.deleteFavorite(route) })
                        }
                    }
                }
            }
            if (model.favorites.isNotEmpty()) {
                HorizontalDivider(Modifier.padding(start = CardMetrics.padding + 42.dp, end = CardMetrics.padding), color = p.hairline)
            }
            CardRow(Modifier.clickable(role = Role.Button) { model.stack.add(Screen.FavoriteEdit(null)) }) {
                SettingLabel(Icons.Add, "경로 추가", Modifier.weight(1f), color = p.blockDone, subtitle = "정해진 시각에 알림도 걸 수 있습니다")
            }
        }
        GroupNote("홈의 승차권이 이 경로로 안내를 시작합니다. 홈에서는 이 순서로 겹치고, 지금 탈 만한 경로가 맨 앞에 옵니다. 오른쪽 손잡이를 끌면 순서를 바꿀 수 있고, 길게 누르면 옮기거나 뺄 수 있습니다.")
    }
}
