package io.github.superrookiee.station.ui

import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.BasicTextField
import android.Manifest
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.model.SubwayLine

private enum class CommuteField(val title: String) { FROM("출발역"), VIA("경유역"), TO("도착역") }

// 즐겨찾기 경로와 알림 시각을 정하는 화면. 새로 만들 때는 `id`가 null이다.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FavoriteEditScreen(model: AppModel, id: String?, onClose: () -> Unit) {
    val p = LocalPalette.current
    val saved = model.favorites.firstOrNull { it.id == id }
    var from by rememberSaveable { mutableStateOf(saved?.from ?: model.departure) }
    var to by rememberSaveable { mutableStateOf(saved?.to) }
    var via by rememberSaveable { mutableStateOf(saved?.via) }
    var name by rememberSaveable { mutableStateOf(saved?.name ?: "") }
    var alarm by rememberSaveable { mutableStateOf(saved?.alarm ?: false) }
    var hour by rememberSaveable { mutableStateOf(saved?.hour ?: 8) }
    var minute by rememberSaveable { mutableStateOf(saved?.minute ?: 0) }
    var weekdays by rememberSaveable { mutableStateOf(saved?.weekdays?.toList() ?: listOf(2, 3, 4, 5, 6)) }
    var picking by rememberSaveable { mutableStateOf<CommuteField?>(null) }
    var pickingTime by rememberSaveable { mutableStateOf(false) }
    val red = if (p.dark) Color(0xFFFF6B60) else Color(0xFFD32F2F)

    // 알림을 켠 경로를 저장할 때, 아직 묻지 않았으면 알림 권한을 묻는다.
    val askNotifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        model.notificationsAsked()
        onClose()
    }

    // 역을 고르는 동안에는 검색 화면을 대신 보인다.
    picking?.let { field ->
        BackHandler { picking = null }
        StationSearchScreen(field.title, "역 이름 또는 초성", model, onBack = { picking = null }) { station ->
            when (field) {
                CommuteField.FROM -> from = station
                CommuteField.VIA -> via = station
                CommuteField.TO -> to = station
            }
            picking = null
        }
        return
    }

    val same = from != null && to != null && SubwayLine.transferKey(from!!) == SubwayLine.transferKey(to!!)
    val canSave = from != null && to != null && !same && (!alarm || weekdays.isNotEmpty())

    CardScreen(
        bar = {
            TopBar(if (saved == null) "즐겨찾기 추가" else "즐겨찾기 편집", onBack = onClose, backLabel = "취소") {
                BarButton("저장", enabled = canSave, strong = true) {
                    val route = FavoriteRoute(from = from!!, to = to!!, via = via, alarm = alarm, hour = hour, minute = minute, weekdays = weekdays.toSet(),
                        name = name.trim().ifEmpty { null })
                    model.saveFavorite(if (saved != null) route.copy(id = saved.id, preferredKind = saved.preferredKind) else route)
                    if (alarm && model.shouldAskNotifications) {
                        askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
                    } else {
                        onClose()
                    }
                }
            }
        },
    ) {
        GroupTitle("이름")
        CardRows {
            row {
                CardRow {
                    Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                        // 비워 두면 붙을 이름을 옅게 보여 준다.
                        if (name.isEmpty()) Label(FavoriteRoute.nextName(model.favorites.filter { it.id != saved?.id }), color = p.hairline, maxLines = 1)
                        BasicTextField(
                            value = name,
                            onValueChange = { name = it.take(20) },
                            singleLine = true,
                            textStyle = textStyle(TextSize.body, color = p.ink),
                            cursorBrush = SolidColor(p.tint),
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                            modifier = Modifier.fillMaxWidth().semantics { contentDescription = "승차권 이름" },
                        )
                    }
                }
            }
        }
        GroupTitle("경로")
        CardRows {
            row { StationPickRow(CommuteField.FROM, from) { picking = CommuteField.FROM } }
            row { StationPickRow(CommuteField.VIA, via, onClear = if (via != null) ({ via = null }) else null) { picking = CommuteField.VIA } }
            row { StationPickRow(CommuteField.TO, to) { picking = CommuteField.TO } }
            if (from != null || to != null) {
                row {
                    CardRow(Modifier.clickable(role = Role.Button) { val old = from; from = to; to = old }) {
                        Icon(Icons.Swap, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp))
                        Spacer(Modifier.width(8.dp))
                        Label("출발역과 도착역 바꾸기", weight = FontWeight.SemiBold)
                    }
                }
            }
        }
        when {
            same -> GroupNote("출발역과 도착역이 같습니다.", red)
            via != null -> GroupNote("경유역은 × 단추로 지울 수 있습니다.")
            else -> GroupNote("경유역을 정하면 그 역을 거치는 길로 안내합니다.")
        }

        GroupTitle("알림")
        CardRows {
            row {
                CardRow(Modifier.clickable(role = Role.Switch) { alarm = !alarm }.semantics { stateDescription = if (alarm) "켜짐" else "꺼짐" }) {
                    Label("정해진 시각에 알림", modifier = Modifier.weight(1f))
                    AppSwitch(alarm, onChange = null)
                }
            }
            if (alarm) {
                row {
                    CardRow(Modifier.clickable(role = Role.Button) { pickingTime = true }) {
                        Label("시각", modifier = Modifier.weight(1f))
                        Box(Modifier.clip(CircleShape).background(p.surfaceSoft).padding(horizontal = 14.dp, vertical = 7.dp)) {
                            Label(clock(hour, minute), weight = FontWeight.Medium)
                        }
                    }
                }
                row {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = CardMetrics.padding, vertical = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        for (day in FavoriteRoute.weekdayOrder) {
                            val on = day in weekdays
                            val name = FavoriteRoute.weekdayNames[day] ?: ""
                            Box(
                                Modifier
                                    .weight(1f)
                                    .aspectRatio(1f)
                                    .clip(CircleShape)
                                    .background(if (on) p.ink else p.canvas)
                                    .clickable(role = Role.Checkbox) { weekdays = if (on) weekdays - day else weekdays + day }
                                    .semantics {
                                        contentDescription = "${name}요일"
                                        selected = on
                                    },
                                contentAlignment = Alignment.Center,
                            ) {
                                Label(name, TextSize.subheadline, FontWeight.Medium, if (on) p.onInk else p.ink)
                            }
                        }
                    }
                }
            }
        }
        GroupNote(if (alarm) "알림을 누르면 이 경로로 바로 안내를 시작합니다." else "켜 두면 고른 요일의 그 시각에 알림이 울립니다.")

        if (saved != null) {
            Spacer(Modifier.size(22.dp))
            CardRows {
                row {
                    CardRow(
                        Modifier.clickable(role = Role.Button) {
                            model.deleteFavorite(saved)
                            onClose()
                        },
                    ) { Label("즐겨찾기에서 빼기", color = red) }
                }
            }
        }
    }

    if (pickingTime) {
        val state = rememberTimePickerState(initialHour = hour, initialMinute = minute, is24Hour = false)
        AlertDialog(
            modifier = Modifier.dialogEdge(),
            onDismissRequest = { pickingTime = false },
            confirmButton = {
                TextButton(onClick = {
                    hour = state.hour
                    minute = state.minute
                    pickingTime = false
                }) { Label("확인", color = p.tint) }
            },
            dismissButton = { TextButton(onClick = { pickingTime = false }) { Label("취소", color = p.tint) } },
            text = { TimePicker(state) },
        )
    }
}

// "오전 8:00"처럼 적은 시각
private fun clock(hour: Int, minute: Int): String {
    val shown = if (hour % 12 == 0) 12 else hour % 12
    return "${if (hour < 12) "오전" else "오후"} $shown:${minute.toString().padStart(2, '0')}"
}

// 역을 고르는 줄. 고른 역은 노선 배지와 함께 오른쪽에 보인다.
@Composable
private fun StationPickRow(field: CommuteField, value: String?, onClear: (() -> Unit)? = null, onClick: () -> Unit) {
    val p = LocalPalette.current
    CardRow(
        Modifier
            .clickable(role = Role.Button, onClickLabel = "역 고르기", onClick = onClick)
            .semantics { contentDescription = "${field.title}, ${value ?: "선택 안 함"}" },
    ) {
        Label(field.title, maxLines = 1)
        // 고른 역은 줄의 오른쪽 끝에 붙인다. 이름이 길면 이름만 줄인다.
        Row(Modifier.weight(1f).padding(start = 12.dp), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
            if (value != null) {
                Label(value, weight = FontWeight.SemiBold, maxLines = 1, modifier = Modifier.weight(1f, fill = false))
                Spacer(Modifier.width(6.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    StationDirectory.lines(value).take(3).forEach { LineBadge(it, compact = true) }
                }
            } else {
                Label(if (field == CommuteField.VIA) "없음" else "선택", weight = p.detailWeight)
            }
        }
        Spacer(Modifier.width(6.dp))
        if (onClear != null) {
            Box(Modifier.size(30.dp).clip(CircleShape).background(p.surfaceSoft).clickable(role = Role.Button, onClick = onClear), contentAlignment = Alignment.Center) {
                Icon(Icons.Close, contentDescription = "${field.title} 지우기", tint = p.ink, modifier = Modifier.size(15.dp))
            }
        } else {
            Chevron()
        }
    }
}
