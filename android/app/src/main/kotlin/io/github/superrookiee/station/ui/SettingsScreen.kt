package io.github.superrookiee.station.ui

import android.os.Build
import android.net.Uri
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import java.time.format.DateTimeFormatter
import java.time.ZoneId
import java.time.Instant
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.BuildConfig
import io.github.superrookiee.station.Screen
import io.github.superrookiee.station.service.SeoulTrainService

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun SettingsScreen(model: AppModel, onBack: () -> Unit) {
    val p = LocalPalette.current
    val settings = model.settings
    val context = LocalContext.current
    // 설정 앱에서 알림을 켜고 돌아왔을 때 바로 반영한다.
    LifecycleResumeEffect(Unit) {
        model.refreshNotificationStatus()
        onPauseOrDispose {}
    }

    CardScreen(bar = { TopBar("설정", onBack) }) {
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
                    TicketBarcode(Modifier.weight(1f).height(34.dp))
                    Label(log.remark, TextSize.subheadline, FontWeight.SemiBold, p.onBlock, maxLines = 1)
                }
            },
        )

        GroupTitle("즐겨찾기 경로")
        CardRows(ruleInset = CardMetrics.padding + 42.dp) {
            for (route in model.favorites) {
                row {
                    var menu by remember { mutableStateOf(false) }
                    Box {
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
                        }
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            DropdownMenuItem(text = { Label("즐겨찾기에서 빼기") }, onClick = { menu = false; model.deleteFavorite(route) })
                        }
                    }
                }
            }
            row {
                CardRow(Modifier.clickable(role = Role.Button) { model.stack.add(Screen.FavoriteEdit(null)) }) {
                    SettingLabel(Icons.Add, "경로 추가", Modifier.weight(1f), color = p.blockDone, subtitle = "정해진 시각에 알림도 걸 수 있습니다")
                }
            }
        }
        GroupNote("홈의 즐겨찾기가 이 경로로 안내를 시작합니다. 길게 누르면 뺄 수 있습니다.")

        GroupTitle("알림")
        CardRows(ruleInset = CardMetrics.padding + 42.dp) {
            if (model.notificationsDenied) {
                row {
                    CardRow(
                        Modifier.clickable(role = Role.Button) {
                            context.startActivity(
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                            )
                        },
                    ) {
                        SettingLabel(
                            Icons.Bell, "알림이 꺼져 있습니다", color = p.blockAlert,
                            subtitle = "눌러서 켜 주세요. 꺼져 있으면 하차 알림이 울리지 않습니다.",
                        )
                    }
                }
            }
            if (model.alarmsInexact && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                row {
                    CardRow(
                        Modifier.clickable(role = Role.Button) {
                            try {
                                context.startActivity(
                                    Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.fromParts("package", context.packageName, null))
                                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                                )
                            } catch (_: ActivityNotFoundException) {
                                // 이 설정 화면이 없는 기기
                            }
                        },
                    ) {
                        SettingLabel(
                            Icons.Clock, "알림이 늦게 울릴 수 있습니다", color = p.blockAlert,
                            subtitle = "눌러서 ‘알람 및 리마인더’를 허용하면 정한 시각에 맞춰 울립니다.",
                        )
                    }
                }
            }
            row { ToggleRow(Icons.Bell, p.blockExtra, "매 정거장 알림", "끄면 내릴 역이 가까워졌을 때부터만 알립니다", settings.stationAlerts) { settings.stationAlerts = it } }
            row {
                CardRow {
                    SettingLabel(
                        Icons.Walk, "하차·환승 알림", Modifier.weight(1f), color = p.blockAlert,
                        subtitle = "${settings.alightStopsBefore}정거장 전부터 역마다 알립니다",
                    )
                    Spacer(Modifier.width(8.dp))
                    Stepper(settings.alightStopsBefore, 1..3, "하차·환승 알림을 울릴 정거장 수") { settings.alightStopsBefore = it }
                }
            }
            row {
                ToggleRow(Icons.Speaker, p.blockArrival, "음성으로 읽기", "하차·환승 알림을 소리 내어 읽습니다", settings.voiceGuide) { settings.voiceGuide = it }
            }
            if (settings.voiceGuide) {
                row {
                    ToggleRow(
                        Icons.Bell, p.blockNotice, "무음 모드에서도 읽기",
                        if (settings.voiceInSilent) "무음 모드여도 소리가 납니다" else "무음 모드일 때는 읽지 않습니다",
                        settings.voiceInSilent,
                    ) { settings.voiceInSilent = it }
                }
            }
            row { ToggleRow(Icons.Sun, p.blockNotice, "안내 중 화면 켜 두기", null, settings.keepAwake) { settings.keepAwake = it } }
            row {
                ToggleRow(Icons.Lock, p.blockDone, "잠금 화면과 알림창에 표시", "앱을 내려 둬도 열차 위치를 계속 확인합니다", settings.liveActivity) {
                    settings.liveActivity = it
                    model.syncLive()
                }
            }
        }
        GroupNote(
            "‘잠금 화면과 알림창에 표시’를 켜 두면 앱을 내려 두거나 화면을 꺼도 실제 열차 위치를 계속 확인합니다. " +
                "꺼 두면 앱이 화면에 떠 있는 동안에만 확인하고, 그 밖에는 예상 시각 기준의 알림만 울립니다. " +
                "‘무음 모드에서도 읽기’를 켜 두면 무음 모드여도 소리가 나므로 이어폰을 쓸 때 켜는 것을 권합니다.",
        )

        GroupTitle("출발역")
        CardRows {
            row {
                ToggleRow(Icons.NearMe, p.blockDone, "가까운 역을 출발역으로", "앱을 열 때 현재 위치로 정합니다", settings.autoDeparture) {
                    settings.autoDeparture = it
                }
            }
        }
        GroupNote("위치 접근을 허용한 경우에만 동작합니다. 위치는 기기 안에서 가까운 역을 찾는 데만 쓰고 저장하거나 전송하지 않습니다.")

        GroupTitle("화면")
        CardRows(ruleInset = CardMetrics.padding + 42.dp) {
            row {
                var menu by remember { mutableStateOf(false) }
                val names = listOf("system" to "시스템 설정", "light" to "라이트", "dark" to "다크")
                CardRow(Modifier.clickable(role = Role.Button) { menu = true }) {
                    SettingLabel(Icons.HalfCircle, "화면 모드", Modifier.weight(1f), color = p.blockArrival)
                    Box {
                        Label(names.firstOrNull { it.first == settings.appearance }?.second ?: "다크", color = p.tint)
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            for ((value, name) in names) {
                                DropdownMenuItem(
                                    text = { Label(name, weight = if (value == settings.appearance) FontWeight.SemiBold else FontWeight.Normal) },
                                    onClick = { menu = false; settings.appearance = value },
                                )
                            }
                        }
                    }
                }
            }
            row {
                CardRow(Modifier.clickable(role = Role.Button) { model.stack.add(Screen.Themes) }) {
                    SettingLabel(Icons.Palette, "테마", Modifier.weight(1f), color = p.blockExtra)
                    Label(settings.theme.spec.name)
                    Spacer(Modifier.width(6.dp))
                    Chevron()
                }
            }
        }

        GroupTitle("정보")
        CardRows(ruleInset = CardMetrics.padding + 42.dp) {
            row {
                CardRow(Modifier.clickable(role = Role.Button) { model.stack.add(Screen.ApiKey) }) {
                    SettingLabel(Icons.Key, "개인 API 키 입력", Modifier.weight(1f), color = p.blockDone)
                    val keys = settings.keys
                    Label(if (keys.keyLooksWrong) "확인 필요" else if (keys.hasOwnKey) "사용 중" else "없음", weight = p.detailWeight)
                    Spacer(Modifier.width(6.dp))
                    Chevron()
                }
            }
            row {
                CardRow {
                    Label("버전", modifier = Modifier.weight(1f))
                    Label(BuildConfig.VERSION_NAME, weight = p.detailWeight)
                }
            }
        }
        GroupNote(
            "열차 운행 정보는 서울특별시 공공데이터(서울 열린데이터광장)를 사용하며, 실제 운행과 차이가 날 수 있습니다. " +
                "역 위치는 © OpenStreetMap contributors, 빠른 환승 위치와 역 사이 운행 시간은 서울교통공사(공공데이터포털·서울 열린데이터광장) 자료를, " +
                "코레일 구간의 운행 시간과 급행 정차역은 한국철도공사 시각표를 썼습니다. " +
                "이 앱은 위치 정보를 포함해 어떤 개인 정보도 수집하거나 외부로 보내지 않습니다.",
        )
    }
}

// 스위치가 달린 설정 한 줄. 줄 어디를 눌러도 켜고 끈다.
@Composable
private fun ToggleRow(icon: ImageVector, color: androidx.compose.ui.graphics.Color, title: String, subtitle: String?, checked: Boolean, onChange: (Boolean) -> Unit) {
    CardRow(
        Modifier
            .clickable(role = Role.Switch) { onChange(!checked) }
            .semantics { stateDescription = if (checked) "켜짐" else "꺼짐" },
    ) {
        SettingLabel(icon, title, Modifier.weight(1f), color = color, subtitle = subtitle)
        Spacer(Modifier.width(8.dp))
        // 줄 전체가 스위치 노릇을 하므로 스위치 자체는 누름을 따로 받지 않는다.
        AppSwitch(checked, onChange = null)
    }
}

// 줄이고 늘리는 단추 한 쌍
@Composable
private fun Stepper(value: Int, range: IntRange, description: String, onChange: (Int) -> Unit) {
    val p = LocalPalette.current
    Row(
        Modifier.clip(CircleShape).background(p.surfaceSoft).semantics { contentDescription = "$description, $value" },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StepButton(Icons.Remove, "줄이기", value > range.first) { onChange(value - 1) }
        Box(Modifier.width(1.dp).height(20.dp).background(p.hairline))
        StepButton(Icons.Add, "늘리기", value < range.last) { onChange(value + 1) }
    }
}

@Composable
private fun StepButton(icon: ImageVector, description: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier.size(width = 46.dp, height = 36.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = description, tint = LocalPalette.current.ink, modifier = Modifier.size(20.dp).alpha(if (enabled) 1f else 0.3f))
    }
}
