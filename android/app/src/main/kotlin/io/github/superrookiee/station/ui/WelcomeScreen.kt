package io.github.superrookiee.station.ui

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.LocationFinder
import io.github.superrookiee.station.model.WelcomeStep

// 처음 실행했을 때 한 번 보여 주는 안내. 권한을 왜 쓰는지 알린 뒤에 테마와 글꼴을 고르고 자주 가는 경로를 넣게 한다.
// 한 화면에 하나씩만 묻는다. 권한의 시스템 창은 두 번 거절하면 다시 띄울 수 없으므로, 이유를 먼저 읽고 답할 수 있게 한다.
@Composable
fun WelcomeScreen(model: AppModel) {
    val p = LocalPalette.current
    val step = model.welcomeStep ?: return
    // 알림 권한은 Android 13부터 묻는다. 그 전에는 처음부터 켜져 있다.
    val asksNotifications = model.shouldAskNotifications
    var asking by rememberSaveable { mutableStateOf(false) }
    var adding by rememberSaveable { mutableStateOf(false) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        asking = false
        model.welcomePermissionsAsked(askedNotifications = asksNotifications)
    }

    // 경로를 넣는 동안에는 홈에서 쓰는 것과 같은 편집 화면을 대신 보인다.
    if (adding) {
        BackHandler { adding = false }
        FavoriteEditScreen(model, id = null, onClose = { adding = false })
        return
    }
    BackHandler(enabled = step.previous != null) { model.backWelcome() }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding().padding(horizontal = CardMetrics.margin)) {
        Crossfade(step, Modifier.weight(1f), animationSpec = tween(250), label = "welcome") { shown ->
            // 단계마다 맨 위에서 다시 시작한다.
            key(shown) {
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(top = 40.dp, bottom = 16.dp)) {
                    Header(shown)
                    Spacer(Modifier.height(28.dp))
                    StepContent(shown, model) { adding = true }
                }
            }
        }
        // 단계마다 주된 버튼은 하나만 둔다. 되돌아가기와 건너뛰기는 그 옆에 작게 놓는다.
        Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            if (step.previous != null) CircleIconButton(Icons.Back, "이전 단계", size = 44.dp) { model.backWelcome() }
            val wide = Modifier.weight(1f)
            when (step) {
                // 안내를 읽은 뒤에는 시스템 창으로 넘어가는 길 하나만 둔다. 고르는 것은 시스템 창에서 한다.
                WelcomeStep.PERMISSIONS -> PillButton("계속", wide, primary = true, enabled = !asking) {
                    asking = true
                    val wanted = LocationFinder.permissions.toMutableList()
                    if (asksNotifications && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) wanted.add(0, Manifest.permission.POST_NOTIFICATIONS)
                    ask.launch(wanted.toTypedArray())
                }
                WelcomeStep.THEME, WelcomeStep.FONT -> PillButton("다음", wide, primary = true) { model.advanceWelcome() }
                WelcomeStep.FAVORITE -> if (model.favorites.isEmpty()) {
                    PillButton("건너뛰기") { model.advanceWelcome() }
                    PillButton("경로 넣기", wide, primary = true) { adding = true }
                } else {
                    PillButton("시작하기", wide, primary = true) { model.advanceWelcome() }
                }
            }
        }
    }
}

@Composable
private fun Header(step: WelcomeStep) {
    val p = LocalPalette.current
    val count = WelcomeStep.entries.size
    if (step == WelcomeStep.PERMISSIONS) {
        AppMark(56.dp)
        Spacer(Modifier.height(14.dp))
    }
    Eyebrow("${step.ordinal + 1} / $count", Modifier.semantics { contentDescription = "${count}단계 가운데 ${step.ordinal + 1}단계" })
    Spacer(Modifier.height(14.dp))
    Label(
        when (step) {
            WelcomeStep.PERMISSIONS -> "내릴 역을 놓치지 않게\n알려 드립니다"
            WelcomeStep.THEME -> "테마를 골라 주세요"
            WelcomeStep.FONT -> "글꼴을 골라 주세요"
            WelcomeStep.FAVORITE -> "자주 가는 경로를\n넣어 두세요"
        },
        TextSize.title, p.displayWeight, modifier = Modifier.semantics { heading() },
    )
    Spacer(Modifier.height(14.dp))
    Label(
        when (step) {
            WelcomeStep.PERMISSIONS -> "시작하기 전에 두 가지 권한을 확인합니다."
            WelcomeStep.THEME -> "고르면 화면이 바로 바뀝니다. 설정에서 언제든지 바꿀 수 있습니다."
            WelcomeStep.FONT -> "역 이름과 시각이 이 글꼴로 보입니다. 테마와 따로 고릅니다."
            WelcomeStep.FAVORITE -> "홈에 승차권으로 놓여, 한 번 눌러 안내를 시작할 수 있습니다."
        },
    )
}

@Composable
private fun StepContent(step: WelcomeStep, model: AppModel, onAdd: () -> Unit) {
    val p = LocalPalette.current
    when (step) {
        WelcomeStep.PERMISSIONS -> {
            Reasons {
                Reason(Icons.Bell, p.blockExtra, "알림", "내릴 역과 갈아탈 역이 가까워지면 알려 드립니다. 앱을 내려 두거나 화면을 잠가도 받을 수 있습니다.")
                Rule()
                Reason(Icons.NearMe, p.blockDone, "위치", "가까운 역을 출발역으로 잡는 데만 씁니다. 위치는 기기 안에서만 쓰고 저장하거나 보내지 않습니다.")
            }
            Spacer(Modifier.height(28.dp))
            Note("허용하지 않아도 앱을 쓸 수 있고, 설정에서 언제든지 바꿀 수 있습니다.")
        }
        WelcomeStep.THEME -> ThemeChoices(model)
        WelcomeStep.FONT -> FontChoices(model)
        WelcomeStep.FAVORITE -> if (model.favorites.isEmpty()) {
            Reasons {
                Reason(Icons.Train, p.blockRoute, "승차권 한 장", "출발역과 도착역을 정해 두면 홈에서 눌러 바로 떠납니다.")
                Rule()
                Reason(Icons.Clock, p.blockAlert, "정해진 시각 알림", "출근 시각처럼 늘 타는 때에 알림을 받고, 눌러서 안내를 시작합니다.")
            }
            Spacer(Modifier.height(28.dp))
            Note("지금 넣지 않아도 홈에서 언제든지 넣을 수 있습니다.")
        } else {
            Reasons {
                model.favorites.forEachIndexed { index, route ->
                    if (index > 0) Rule()
                    Reason(Icons.Train, p.blockRoute, route.label, listOfNotNull(route.title, route.detail).joinToString(" · "))
                }
            }
            Spacer(Modifier.height(28.dp))
            PillButton("경로 하나 더 넣기", onClick = onAdd)
        }
    }
}

@Composable
private fun Reasons(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().card().padding(horizontal = CardMetrics.padding)) { content() }
}

@Composable
private fun Rule() {
    Box(Modifier.padding(start = 42.dp).fillMaxWidth().height(1.dp).background(LocalPalette.current.hairline))
}

@Composable
private fun Reason(icon: ImageVector, color: Color, title: String, text: String) {
    Row(Modifier.fillMaxWidth().padding(vertical = 16.dp).semantics(mergeDescendants = true) {}) {
        IconBubble(icon, color)
        Spacer(Modifier.width(12.dp))
        Column {
            Label(title, weight = FontWeight.SemiBold)
            Spacer(Modifier.height(4.dp))
            Label(text, TextSize.footnote)
        }
    }
}
