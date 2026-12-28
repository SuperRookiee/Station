package io.github.superrookiee.station

import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Rect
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
import io.github.superrookiee.station.ui.BarButton
import io.github.superrookiee.station.ui.FavoriteEditScreen
import io.github.superrookiee.station.ui.HomeScreen
import io.github.superrookiee.station.ui.PassScreen
import io.github.superrookiee.station.ui.Label
import io.github.superrookiee.station.ui.LocalPalette
import io.github.superrookiee.station.ui.NetworkMapScreen
import io.github.superrookiee.station.ui.SettingsScreen
import io.github.superrookiee.station.ui.dialogEdge
import io.github.superrookiee.station.ui.StationSearchScreen
import io.github.superrookiee.station.ui.StationTheme
import io.github.superrookiee.station.ui.FontPickerScreen
import io.github.superrookiee.station.ui.ThemePickerScreen
import io.github.superrookiee.station.ui.TripScreen
import io.github.superrookiee.station.ui.WelcomeScreen

class MainActivity : ComponentActivity() {
    private val model: AppModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) openNotification(intent)
        setContent {
            StationTheme(model.settings.theme, model.settings.font, model.settings.appearance) {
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
        openNotification(intent)
    }

    // 즐겨찾기 경로의 알림을 눌러 들어왔으면 그 경로로 안내를 시작한다.
    private fun openNotification(intent: Intent?) {
        if (intent?.getBooleanExtra("showTrip", false) == true) {
            intent.removeExtra("showTrip")
            model.showTrip()
            return
        }
        val id = intent?.getStringExtra(FavoriteAlarms.EXTRA_FAVORITE) ?: return
        intent.removeExtra(FavoriteAlarms.EXTRA_FAVORITE)
        model.openFavorite(id)
    }
}

@Composable
private fun App(model: AppModel) {
    val trip = model.trip
    val screen = model.stack.lastOrNull()
    var ticketSource by remember { mutableStateOf<Rect?>(null) }
    when {
        // 안내 화면은 다른 화면을 모두 덮는다.
        trip != null && !model.tripHidden -> {
            val origin = remember(trip) { ticketSource }
            LaunchedEffect(trip) { ticketSource = null }
            TripScreen(trip, model, origin) { title, prompt, exclude, onBack, onSelect ->
                // 안내 중에 출발역·경유역·도착역을 바꿀 때도 홈과 같은 역 검색 화면을 쓴다.
                StationSearchScreen(title, prompt, model, exclude = exclude, onBack = onBack, onSelect = onSelect)
            }
        }
        // 처음 실행하면 권한과 테마·글꼴·즐겨찾기를 차례로 안내한다.
        model.needsWelcome -> WelcomeScreen(model)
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
                    // 헤더를 눌러 들어온 길은 가장 짧게 둔다. 역을 고르면 출발 준비 시트를 거치지 않고 바로 안내를 시작한다.
                    Screen.SearchPurpose.DESTINATION -> StationSearchScreen(
                        model.departure?.let { "${it}에서" } ?: "도착역", "도착역 이름 또는 초성", model,
                        exclude = model.departure, onBack = back,
                        trailing = { BarButton("출발역 변경") { model.stack.add(Screen.Search(Screen.SearchPurpose.DEPARTURE)) } },
                    ) {
                        back()
                        model.startTrip(it)
                    }
                    Screen.SearchPurpose.VIA -> StationSearchScreen("경유역", "거쳐 갈 역 이름 또는 초성", model, exclude = model.departure, onBack = back) {
                        model.via = it
                        back()
                    }
                }
                Screen.Settings -> SettingsScreen(model, onBack = back)
                Screen.Pass -> PassScreen(model, onBack = back)
                Screen.Themes -> ThemePickerScreen(model, onBack = back)
                Screen.Fonts -> FontPickerScreen(model, onBack = back)
                Screen.ApiKey -> ApiKeyScreen(model, onBack = back)
                is Screen.FavoriteEdit -> FavoriteEditScreen(model, screen.id, onClose = back)
                Screen.Map -> NetworkMapScreen(
                    model = model,
                    departure = model.departure,
                    onSetDeparture = { model.chooseDeparture(it) },
                    onStartTrip = {
                        back()
                        model.prepare(it)
                    },
                    onBack = back,
                )
            }
        }
        else -> HomeScreen(model) { ticketSource = it }
    }

    model.replacement?.let { next ->
        AlertDialog(
            modifier = Modifier.dialogEdge(),
            onDismissRequest = model::cancelReplacement,
            title = { Label("진행 중인 안내를 끝내고 새로 출발할까요?") },
            text = { Label("새 도착역은 ${next.destination}입니다.") },
            confirmButton = {
                TextButton(onClick = { model.startTrip(next.destination, next.autoPick, next.card, confirmed = true) }) {
                    Label("새 안내 시작", color = LocalPalette.current.danger)
                }
            },
            dismissButton = { TextButton(onClick = model::cancelReplacement) { Label("취소") } },
        )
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
