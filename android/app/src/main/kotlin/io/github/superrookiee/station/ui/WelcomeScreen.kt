package io.github.superrookiee.station.ui

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.LocationFinder

// 처음 실행했을 때 한 번 보여 주는 화면. 어떤 권한을 왜 쓰는지 알린 뒤에 시스템의 허용 창을 띄운다.
// 시스템 창은 두 번 거절하면 다시 띄울 수 없으므로, 이유를 먼저 읽고 답할 수 있게 한다.
@Composable
fun WelcomeScreen(model: AppModel) {
    val p = LocalPalette.current
    // 알림 권한은 Android 13부터 묻는다. 그 전에는 처음부터 켜져 있다.
    val asksNotifications = model.shouldAskNotifications
    var asking by rememberSaveable { mutableStateOf(false) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        model.welcomeDone(askedNotifications = asksNotifications)
    }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding().padding(horizontal = CardMetrics.margin)) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(top = 40.dp, bottom = 16.dp)) {
            AppMark(56.dp)
            Spacer(Modifier.height(14.dp))
            Label("내릴 역을 놓치지 않게\n알려 드립니다", TextSize.title, p.displayWeight, modifier = Modifier.semantics { heading() })
            Spacer(Modifier.height(14.dp))
            Label("시작하기 전에 두 가지 권한을 확인합니다.")
            Spacer(Modifier.height(28.dp))

            Column(Modifier.fillMaxWidth().card().padding(horizontal = CardMetrics.padding)) {
                Reason(Icons.Bell, p.blockExtra, "알림", "내릴 역과 갈아탈 역이 가까워지면 알려 드립니다. 앱을 내려 두거나 화면을 잠가도 받을 수 있습니다.")
                Box(Modifier.padding(start = 42.dp).fillMaxWidth().height(1.dp).background(p.hairline))
                Reason(Icons.NearMe, p.blockDone, "위치", "가까운 역을 출발역으로 잡는 데만 씁니다. 위치는 기기 안에서만 쓰고 저장하거나 보내지 않습니다.")
            }
            Spacer(Modifier.height(28.dp))
            Note("허용하지 않아도 앱을 쓸 수 있고, 설정에서 언제든지 바꿀 수 있습니다.")
        }
        // 안내를 읽은 뒤에는 시스템 창으로 넘어가는 길 하나만 둔다. 고르는 것은 시스템 창에서 한다.
        PillButton("계속", Modifier.fillMaxWidth().padding(vertical = 12.dp), primary = true, enabled = !asking) {
            asking = true
            val wanted = LocationFinder.permissions.toMutableList()
            if (asksNotifications && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) wanted.add(0, Manifest.permission.POST_NOTIFICATIONS)
            ask.launch(wanted.toTypedArray())
        }
    }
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
