package io.github.superrookiee.station

import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.edit
import androidx.lifecycle.AndroidViewModel
import io.github.superrookiee.station.model.RouteOption
import io.github.superrookiee.station.model.RoutePlanner
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.service.KeyChoice
import io.github.superrookiee.station.service.SeoulTrainService
import io.github.superrookiee.station.service.TrainService
import io.github.superrookiee.station.ui.ThemeStyle
import org.json.JSONArray

// 홈 위에 쌓이는 화면
sealed interface Screen {
    enum class SearchPurpose { DEPARTURE, VIA, FAVORITE }

    data class Search(val purpose: SearchPurpose) : Screen
}

// 지금 보고 있는 경로: 같은 출발·도착역으로 고를 수 있는 경로들과 그 가운데 고른 것.
data class RouteState(val from: String, val to: String, val via: String?, val options: List<RouteOption>, val kind: RouteOption.Kind) {
    val option: RouteOption get() = options.firstOrNull { it.kind == kind } ?: options[0]
}

// 앱의 상태. 저장하는 값의 이름은 iOS 앱의 것과 같다.
class AppModel(app: Application) : AndroidViewModel(app) {
    private val prefs: SharedPreferences = app.getSharedPreferences("station", Context.MODE_PRIVATE)

    // 화면 모드: "system"(기기 설정), "light", "dark". 따로 고르지 않았다면 다크 모드다.
    var appearance by mutableStateOf(prefs.getString("appearance", null) ?: "dark")
        private set
    var theme by mutableStateOf(ThemeStyle.stored(prefs.getString("theme", null)) ?: ThemeStyle.STANDARD)
        private set

    // 어느 인증키를 쓰는지. 개인 키를 넣는 설정 화면은 아직 없어서, 빌드에 넣은 키나 공개 샘플 키를 쓴다.
    val keys = KeyChoice(personal = "", builtIn = KeyChoice.builtIn(BuildConfig.SEOUL_API_KEY))
    val service: TrainService get() = SeoulTrainService(keys.effectiveKey)

    // 홈 위에 쌓인 화면들. 맨 끝이 지금 보이는 화면이다.
    val stack = mutableStateListOf<Screen>()

    var departure by mutableStateOf(prefs.getString("departure", null)?.takeIf(StationDirectory::contains))
        private set

    // 거쳐 갈 역. 이번 경로에만 쓰고, 경로 화면을 닫으면 지운다.
    var via by mutableStateOf<String?>(null)

    // 저장된 이름 가운데 지금 역 목록에 없는 것은 버린다.
    var favorites by mutableStateOf(readList("favoriteStations"))
        private set
    var recents by mutableStateOf(readList("recentStations"))
        private set

    // 경로가 여럿일 때 마지막으로 고른 기준. 고른 적이 없으면 null이고, 그때는 앱이 알아서 정한다.
    private var routePreference: RouteOption.Kind? = RouteOption.Kind.of(prefs.getString("routePreference", null))

    var route by mutableStateOf<RouteState?>(null)
        private set
    var alertMessage by mutableStateOf<String?>(null)

    private fun readList(key: String): List<String> {
        val raw = prefs.getString(key, null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            (0 until array.length()).map(array::getString).filter(StationDirectory::contains)
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun writeList(key: String, value: List<String>) = prefs.edit { putString(key, JSONArray(value).toString()) }

    fun chooseDeparture(station: String) {
        departure = station
        prefs.edit { putString("departure", station) }
    }

    fun isFavorite(station: String): Boolean = station in favorites

    fun toggleFavorite(station: String) {
        favorites = if (station in favorites) favorites - station else favorites + station
        writeList("favoriteStations", favorites)
    }

    fun removeRecent(station: String) {
        recents = recents - station
        writeList("recentStations", recents)
    }

    fun clearRecents() {
        recents = emptyList()
        writeList("recentStations", recents)
    }

    // 저장된 출발역에서 `destination`까지 경로를 찾아 보여 준다.
    fun startTrip(destination: String) {
        val from = departure
        if (from == null) {
            alertMessage = "출발역을 먼저 정해 주세요."
            return
        }
        // 경유역이 출발역이나 도착역과 같으면 거칠 것이 없다.
        val key = SubwayLine::transferKey
        via?.let { if (key(it) == key(from) || key(it) == key(destination)) via = null }
        val stop = via
        val options = RoutePlanner.options(from, destination, stop)
        if (options.isEmpty()) {
            alertMessage = when {
                from == destination -> "출발역과 도착역이 같습니다."
                stop != null -> "${from}에서 ${stop}을(를) 거쳐 ${destination}까지 가는 경로를 찾지 못했습니다."
                else -> "${from}에서 ${destination}까지 가는 경로를 찾지 못했습니다."
            }
            return
        }
        val wanted = routePreference ?: RoutePlanner.suggestedKind(options)
        val chosen = options.firstOrNull { it.kind == wanted } ?: options[0]
        recents = (listOf(destination) + (recents - destination)).take(8)
        writeList("recentStations", recents)
        route = RouteState(from, destination, stop, options, chosen.kind)
    }

    // 경로 화면에서 다른 경로를 골랐을 때. 고른 기준은 다음에도 적용한다.
    fun chooseRoute(kind: RouteOption.Kind) {
        val current = route ?: return
        if (kind == current.kind || current.options.none { it.kind == kind }) return
        routePreference = kind
        prefs.edit { putString("routePreference", kind.raw) }
        route = current.copy(kind = kind)
    }

    fun endTrip() {
        route = null
        via = null
    }
}
