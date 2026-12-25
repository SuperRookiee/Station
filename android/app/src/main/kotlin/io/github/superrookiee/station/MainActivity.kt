package io.github.superrookiee.station

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import io.github.superrookiee.station.ui.HomeScreen
import io.github.superrookiee.station.ui.Label
import io.github.superrookiee.station.ui.LocalPalette
import io.github.superrookiee.station.ui.RouteScreen
import io.github.superrookiee.station.ui.StationSearchScreen
import io.github.superrookiee.station.ui.StationTheme

class MainActivity : ComponentActivity() {
    private val model: AppModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            StationTheme(model.theme, model.appearance) {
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
}

@Composable
private fun App(model: AppModel) {
    val route = model.route
    val screen = model.stack.lastOrNull()
    when {
        // 경로 화면은 다른 화면을 모두 덮는다.
        route != null -> {
            BackHandler { model.endTrip() }
            RouteScreen(model, route)
        }
        screen is Screen.Search -> {
            val back = { model.stack.clear() }
            BackHandler(onBack = back)
            when (screen.purpose) {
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
        }
        else -> HomeScreen(model)
    }

    model.alertMessage?.let { message ->
        AlertDialog(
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
