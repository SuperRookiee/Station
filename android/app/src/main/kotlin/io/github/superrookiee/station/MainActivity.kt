package io.github.superrookiee.station

import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.ui.Modifier
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import io.github.superrookiee.station.ui.ApiKeyScreen
import io.github.superrookiee.station.ui.CommuteEditScreen
import io.github.superrookiee.station.ui.HomeScreen
import io.github.superrookiee.station.ui.Label
import io.github.superrookiee.station.ui.LocalPalette
import io.github.superrookiee.station.ui.NetworkMapScreen
import io.github.superrookiee.station.ui.SettingsScreen
import io.github.superrookiee.station.ui.dialogEdge
import io.github.superrookiee.station.ui.StationSearchScreen
import io.github.superrookiee.station.ui.StationTheme
import io.github.superrookiee.station.ui.ThemePickerScreen
import io.github.superrookiee.station.ui.TripScreen

class MainActivity : ComponentActivity() {
    private val model: AppModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) openCommute(intent)
        setContent {
            StationTheme(model.settings.theme, model.settings.appearance) {
                // 상태 막대의 글씨 색을 화면 바탕에 맞춘다.
                val dark = LocalPalette.current.dark
                DisposableEffect(dark) {
                    val style = if (dark) SystemBarStyle.dark(Color.TRANSPARENT) else SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                    enableEdgeToEdge(statusBarStyle = style, navigationBarStyle = style)
                    onDispose {}
                }
                App(model)
            }
        }
    }

    override fun onStart() {
        super.onStart()
        // 앱이 화면에 없을 때는 안내 현황을 새로 띄울 수 없으므로, 다시 떴을 때 맞춘다.
        model.syncLive()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openCommute(intent)
    }

    // 출퇴근 알림을 눌러 들어왔으면 그 경로로 안내를 시작한다.
    private fun openCommute(intent: Intent?) {
        val id = intent?.getStringExtra(CommuteAlarms.EXTRA_COMMUTE) ?: return
        intent.removeExtra(CommuteAlarms.EXTRA_COMMUTE)
        model.openCommute(id)
    }
}

@Composable
private fun App(model: AppModel) {
    val trip = model.trip
    val screen = model.stack.lastOrNull()
    when {
        // 안내 화면은 다른 화면을 모두 덮는다.
        trip != null -> TripScreen(trip, model) { title, prompt, exclude, onBack, onSelect ->
            // 안내 중에 출발역·경유역을 바꿀 때도 홈과 같은 역 검색 화면을 쓴다.
            StationSearchScreen(title, prompt, model, exclude = exclude, onBack = onBack, onSelect = onSelect)
        }
        screen != null -> {
            // 뒤로 가면 한 화면씩 걷어 낸다. 역을 고른 뒤에는 그 검색 화면만 닫는다.
            val back: () -> Unit = { model.stack.removeLastOrNull() }
            BackHandler(onBack = back)
            when (screen) {
                is Screen.Search -> when (screen.purpose) {
                    Screen.SearchPurpose.DEPARTURE -> StationSearchScreen("출발역", "출발역 이름 또는 초성", model, onBack = back) {
                        model.chooseDeparture(it)
                        back()
                    }
                    Screen.SearchPurpose.VIA -> StationSearchScreen("경유역", "거쳐 갈 역 이름 또는 초성", model, exclude = model.departure, onBack = back) {
                        model.via = it
                        back()
                    }
                    Screen.SearchPurpose.FAVORITE -> StationSearchScreen("즐겨찾기에 추가", "역 이름 또는 초성", model, onBack = back) {
                        if (!model.isFavorite(it)) model.toggleFavorite(it)
                        back()
                    }
                }
                Screen.Settings -> SettingsScreen(model, onBack = back)
                Screen.Themes -> ThemePickerScreen(model, onBack = back)
                Screen.ApiKey -> ApiKeyScreen(model, onBack = back)
                is Screen.CommuteEdit -> CommuteEditScreen(model, screen.kind, onClose = back)
                Screen.Map -> NetworkMapScreen(
                    departure = model.departure,
                    onSetDeparture = { model.chooseDeparture(it) },
                    onStartTrip = { model.startTrip(it) },
                    onBack = back,
                )
            }
        }
        else -> HomeScreen(model)
    }

    model.alertMessage?.let { message ->
        AlertDialog(
            modifier = Modifier.dialogEdge(),
            onDismissRequest = { model.alertMessage = null },
            title = { Label("확인해 주세요", weight = androidx.compose.ui.text.font.FontWeight.SemiBold) },
            text = { Label(message, io.github.superrookiee.station.ui.TextSize.subheadline) },
            confirmButton = { TextButton(onClick = { model.alertMessage = null }) { Label("확인", color = LocalPalette.current.tint) } },
            dismissButton = if (model.departure == null) {
                {
                    TextButton(onClick = {
                        model.alertMessage = null
                        model.stack.add(Screen.Search(Screen.SearchPurpose.DEPARTURE))
                    }) { Label("출발역 정하기", color = LocalPalette.current.tint) }
                }
            } else {
                null
            },
        )
    }
}
