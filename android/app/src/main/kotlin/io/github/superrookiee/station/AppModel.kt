package io.github.superrookiee.station

import android.app.AlarmManager
import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.edit
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.WelcomeStep
import io.github.superrookiee.station.model.RideLog
import io.github.superrookiee.station.model.Leg
import io.github.superrookiee.station.model.RouteOption
import io.github.superrookiee.station.model.SeoulTime
import io.github.superrookiee.station.model.RoutePlanner
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.service.KeyChoice
import io.github.superrookiee.station.service.SeoulTrainService
import io.github.superrookiee.station.service.TrainService
import io.github.superrookiee.station.trip.InAppBanner
import io.github.superrookiee.station.trip.Notifier
import io.github.superrookiee.station.trip.Speaker
import io.github.superrookiee.station.trip.TripHost
import io.github.superrookiee.station.trip.TripLive
import io.github.superrookiee.station.trip.TripService
import io.github.superrookiee.station.trip.TripTracker
import java.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import org.json.JSONArray
import org.json.JSONObject

// 홈 위에 쌓이는 화면
sealed interface Screen {
    enum class SearchPurpose { DEPARTURE, DESTINATION, VIA }

    data class Search(val purpose: SearchPurpose) : Screen
    data object Settings : Screen
    data object Pass : Screen
    data object Themes : Screen
    data object Fonts : Screen
    data object ApiKey : Screen
    data object Map : Screen

    // 즐겨찾기 경로와 알림 시각을 정하는 화면. 새로 만들 때는 `id`가 null이다.
    data class FavoriteEdit(val id: String?) : Screen
}

// 앱의 상태. 저장하는 값의 이름은 iOS 앱의 것과 같다.
class AppModel(app: Application) : AndroidViewModel(app), TripHost {
    private val prefs: SharedPreferences = app.getSharedPreferences("station", Context.MODE_PRIVATE)

    val settings = AppSettings(prefs)
    private val location = LocationFinder(app)

    private val notifier = Notifier(app)
    private val speaker = Speaker(app)

    init {
        TripLive.onEnd = { endTrip() }
    }

    // 어느 인증키를 쓰는지: 개인 키, 빌드에 넣은 키, 공개 샘플 키 순이다.
    val keys: KeyChoice get() = settings.keys
    val service: TrainService get() = SeoulTrainService(keys.effectiveKey)

    // 홈 위에 쌓인 화면들. 맨 끝이 지금 보이는 화면이다.
    val stack = mutableStateListOf<Screen>()

    var departure by mutableStateOf(prefs.getString("departure", null)?.takeIf(StationDirectory::contains))
        private set

    // 출발역을 현재 위치로 잡았는지 (직접 고르면 거짓)
    var departureIsAuto by mutableStateOf(false)
        private set
    var isLocating by mutableStateOf(false)
        private set
    private var lastAutoDetect = 0L

    // 지금 있는 곳에서 가까운 역들. 위치 접근을 허용한 경우에만 채워진다.
    var nearby by mutableStateOf(emptyList<String>())
        private set
    private var lastNearby = 0L

    // 거쳐 갈 역. 이번 경로에만 쓰고, 경로 화면을 닫으면 지운다.
    override var via by mutableStateOf<String?>(null)

    // 즐겨찾기에 둔 경로들. 누르면 그 경로로 바로 안내를 시작한다.
    // 이름이 생기기 전에 저장한 경로에도 이름을 붙여 둔다.
    var favorites by mutableStateOf(FavoriteRoute.named(readFavorites()))
        private set

    // 저장된 이름 가운데 지금 역 목록에 없는 것은 버린다.
    var recents by mutableStateOf(readList("recentStations"))
    // 지금까지 도착한 탑승의 합계. 내 경로 화면에 적는다.
    var rideLog by mutableStateOf(
        prefs.getString(RIDE_LOG_KEY, null)?.let { runCatching { Json.decodeFromString(RideLog.serializer(), it) }.getOrNull() } ?: RideLog(),
    )
        private set
    // 기록에 이미 더한 안내. 도착한 뒤에도 안내가 화면에 남아 여러 번 갱신되므로 한 번만 세려고 둔다.
    private var loggedTrip: TripTracker? = null
        private set

    // 지금 하고 있는 안내. 없으면 null.
    var simpleNextTrip by mutableStateOf(false)
    // 출발 준비 시트에 올린 도착역. 경유역을 찾으러 다른 화면에 다녀와도 남아 있도록 여기에 둔다.
    var preparing by mutableStateOf<String?>(null)
        private set
    var trip by mutableStateOf<TripTracker?>(null)
        private set

    var tripHidden by mutableStateOf(false)
        private set
    data class Replacement(val destination: String, val autoPick: Boolean, val card: FavoriteRoute?)
    var replacement by mutableStateOf<Replacement?>(null)
        private set

    override fun showHome() {
        tripHidden = true
        via = null
        notifier.onForeground = null
    }

    fun showTrip() {
        val current = trip ?: return
        stack.clear()
        replacement = null
        cancelPrepare()
        via = current.via
        tripHidden = false
        notifier.onForeground = { title, body -> showBanner(title, body) }
    }

    fun cancelReplacement() {
        replacement = null
        cancelPrepare()
    }

    // 지금 안내의 출발·도착역으로 고를 수 있는 경로들. 하나뿐이면 고를 것이 없다.
    override var routeOptions by mutableStateOf(emptyList<RouteOption>())
        private set

    // 지금 안내 중인 경로
    override var routeKind by mutableStateOf(RouteOption.Kind.FASTEST)
        private set

    // 지금 화면 위에 떠 있는 알림 배너
    override var banner by mutableStateOf<InAppBanner?>(null)
        private set

    // 안내 중인지. 안내 중에는 출발역을 저절로 바꾸지 않는다.
    val tripActive: Boolean get() = trip != null

    override val usesSampleKey: Boolean get() = keys.usesSampleKey
    override val alightStopsBefore: Int get() = settings.alightStopsBefore
    override val keepAwake: Boolean get() = settings.keepAwake

    // 안내 화면에서 출발역을 바꿀 때
    override fun changeDeparture(station: String) = chooseDeparture(station)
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

    fun chooseDeparture(station: String, auto: Boolean = false) {
        if (departure != station) {
            departure = station
            prefs.edit { putString("departure", station) }
        }
        departureIsAuto = auto
    }

    // MARK: - 출발역 자동 인식

    val locationAuthorized: Boolean get() = location.isAuthorized

    // 현재 위치에서 가장 가까운 역을 출발역으로 잡는다.
    // 사용자가 누른 경우에만 실패를 알린다. 자동으로 돌 때는 조용히 넘어간다. 권한은 화면이 먼저 묻는다.
    fun detectDeparture(userInitiated: Boolean) {
        if (tripActive || isLocating) return
        if (!userInitiated) {
            if (!settings.autoDeparture || !location.isAuthorized) return
            val now = SystemClock.elapsedRealtime()
            if (lastAutoDetect != 0L && now - lastAutoDetect < 120_000) return
            lastAutoDetect = now
        }
        isLocating = true
        viewModelScope.launch {
            try {
                when (val found = location.nearestStation()) {
                    is LocationFinder.Found.Station -> chooseDeparture(found.name, auto = true)
                    is LocationFinder.Found.Failed -> if (userInitiated) alertMessage = found.failure.message
                }
            } finally {
                isLocating = false
            }
        }
    }

    // 위치 권한을 묻고 거절당했을 때
    fun locationDenied() {
        alertMessage = LocationFinder.Failure.DENIED.message
    }

    // 검색 화면에 먼저 보여 줄 가까운 역을 다시 찾는다. 권한을 묻지는 않는다.
    fun refreshNearby() {
        // 검색 칸을 여닫을 때마다 위치를 다시 잡지는 않는다.
        val now = SystemClock.elapsedRealtime()
        if (!location.isAuthorized || (lastNearby != 0L && now - lastNearby < 60_000)) return
        lastNearby = now
        viewModelScope.launch {
            val found = location.nearbyStations(3).filter(StationDirectory::contains)
            if (found.isNotEmpty() || nearby.isEmpty()) nearby = found
        }
    }

    // MARK: - 즐겨찾기 경로

    // 저장해 둔 경로를 읽는다. 예전 버전은 출근·퇴근 경로와 자주 가는 역을 따로 두었으므로, 한 번만 경로로 옮긴다.
    private fun readFavorites(): List<FavoriteRoute> {
        FavoriteAlarms.stored(getApplication())?.let { return it }
        if (!prefs.contains("commutes") && !prefs.contains("favoriteStations")) return emptyList()
        val moved = FavoriteRoute.migrated(prefs.getString("commutes", null), readList("favoriteStations"),
            prefs.getString("departure", null)?.takeIf(StationDirectory::contains), StationDirectory::contains)
        prefs.edit(commit = true) {
            putString(FavoriteAlarms.ROUTES_KEY, Json.encodeToString(ListSerializer(FavoriteRoute.serializer()), moved))
            remove("commutes")
            remove("favoriteStations")
        }
        FavoriteAlarms.sync(getApplication(), moved)
        return moved
    }

    // 즐겨찾기 경로에 나오는 역들. 역을 찾는 화면에서 먼저 보여 준다.
    val favoriteStations: List<String> get() = favorites.flatMap { listOf(it.to, it.from) }.distinct()

    fun favorite(from: String, to: String, via: String?): FavoriteRoute? = favorites.firstOrNull { it.matches(from, to, via) }

    // 새 경로를 넣거나, 같은 `id`의 경로를 고친다.
    fun saveFavorite(route: FavoriteRoute) {
        favorites = FavoriteRoute.named(if (favorites.any { it.id == route.id }) favorites.map { if (it.id == route.id) route else it } else favorites + route)
        favoritesChanged()
    }

    fun chooseFavoriteRoute(route: FavoriteRoute, kind: RouteOption.Kind) {
        favorites = favorites.map { if (it.id == route.id) it.copy(preferredKind = kind.raw) else it }
        persistFavorites()
    }

    fun deleteFavorite(route: FavoriteRoute) {
        favorites = favorites.filter { it.id != route.id }
        favoritesChanged()
    }

    // 즐겨찾기의 순서를 바꾼다. 홈의 승차권도 이 순서로 겹친다.
    fun moveFavorite(route: FavoriteRoute, index: Int) {
        val moved = FavoriteRoute.moved(favorites, route.id, index)
        if (moved == favorites) return
        favorites = moved
        favoritesChanged()
    }

    override fun isFavorite(from: String, to: String, via: String?): Boolean = favorite(from, to, via) != null

    // 그 경로가 즐겨찾기에 있으면 빼고, 없으면 넣는다.
    override fun toggleFavorite(from: String, to: String, via: String?) {
        val saved = favorite(from, to, via)
        if (saved != null) {
            deleteFavorite(saved)
        } else if (SubwayLine.transferKey(from) != SubwayLine.transferKey(to)) {
            saveFavorite(FavoriteRoute(from = from, to = to, via = via))
        }
    }

    // `autoPick`이면 출발역으로 먼저 들어올 열차를 스스로 고른다. 홈의 승차권에서 바로 떠날 때 쓴다.
    fun startFavorite(route: FavoriteRoute, autoPick: Boolean = false) {
        chooseDeparture(route.from)
        via = route.via
        startTrip(route.to, autoPick, route)
    }

    // 즐겨찾기 경로의 알림을 눌러 앱을 열었을 때. 이미 안내 중이면 건드리지 않는다.
    fun openFavorite(id: String) {
        val route = favorites.firstOrNull { it.id == id } ?: return
        if (trip == null) startFavorite(route)
    }

    private fun persistFavorites() {
        // 알람이 읽기 전에 저장이 끝나 있도록 바로 쓴다.
        prefs.edit(commit = true) { putString(FavoriteAlarms.ROUTES_KEY, Json.encodeToString(ListSerializer(FavoriteRoute.serializer()), favorites)) }
    }

    private fun favoritesChanged() {
        persistFavorites()
        FavoriteAlarms.sync(getApplication(), favorites)
    }

    // MARK: - 알림과 조회 한도

    // 사용자가 알림을 꺼 두어 하차 알림이 울리지 않는 상태
    override var notificationsDenied by mutableStateOf(false)
        private set

    // 알림 권한을 한 번이라도 물었는지. 묻기 전에는 꺼져 있어도 "꺼 두었다"고 보지 않는다.
    private var askedNotifications: Boolean
        get() = prefs.getBoolean("askedNotifications", false)
        set(value) = prefs.edit { putBoolean("askedNotifications", value) }

    // 시스템이 알림을 정한 시각에 맞춰 울리게 해 주지 않는 상태 (Android 12 이상의 '알람 및 리마인더'가 꺼져 있을 때).
    // 이때는 시스템이 알림을 조금 늦출 수 있다.
    var alarmsInexact by mutableStateOf(false)
        private set

    override fun refreshNotificationStatus() {
        val enabled = NotificationManagerCompat.from(getApplication()).areNotificationsEnabled()
        notificationsDenied = !enabled && (askedNotifications || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU)
        val inexact = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            getApplication<Application>().getSystemService(AlarmManager::class.java)?.canScheduleExactAlarms() == false
        // 방금 허용했으면 걸어 둔 즐겨찾기 알림을 정확한 것으로 다시 건다.
        if (alarmsInexact && !inexact) FavoriteAlarms.sync(getApplication(), favorites)
        alarmsInexact = inexact
    }

    // 알림 권한을 물은 뒤에 화면이 부른다.
    override fun notificationsAsked() {
        askedNotifications = true
        refreshNotificationStatus()
    }

    // 안내를 시작할 때 알림 권한을 물어야 하는지 (Android 13 이상에서, 아직 묻지 않았을 때)
    override val shouldAskNotifications: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !askedNotifications &&
            !NotificationManagerCompat.from(getApplication()).areNotificationsEnabled()

    // MARK: - 처음 실행

    // 처음 실행 안내에서 지금 보여 줄 단계. 안내를 마쳤으면 null.
    // 안내 도중에 앱이 꺼져도 이어서 보여 주려고 단계를 적어 둔다.
    var welcomeStep by mutableStateOf(
        WelcomeStep.resume(
            finished = prefs.getBoolean("welcomed", false),
            saved = prefs.getInt("welcomeStep", -1).takeIf { it >= 0 },
            canAskPermissions = !location.isAuthorized || shouldAskNotifications,
        ),
    )
        private set

    val needsWelcome: Boolean get() = welcomeStep != null

    // 처음 실행 안내의 권한 단계에서 권한을 물은 뒤에 화면이 부른다. 거절해도 앱은 쓸 수 있으므로 답이 무엇이든 넘어간다.
    fun welcomePermissionsAsked(askedNotifications: Boolean) {
        if (askedNotifications) notificationsAsked() else refreshNotificationStatus()
        advanceWelcome()
    }

    // 다음 단계로 넘어간다. 마지막 단계였으면 안내를 마친다.
    fun advanceWelcome() {
        val next = welcomeStep?.next
        if (next != null) {
            moveWelcome(next)
        } else {
            prefs.edit { putBoolean("welcomed", true).remove("welcomeStep") }
            welcomeStep = null
        }
    }

    fun backWelcome() {
        welcomeStep?.previous?.let(::moveWelcome)
    }

    private fun moveWelcome(step: WelcomeStep) {
        prefs.edit { putInt("welcomeStep", step.ordinal) }
        welcomeStep = step
    }

    // 실시간 조회 한도를 넘었다는 답을 마지막으로 받은 때 (밀리초). 그 뒤로 조회에 성공하면 지운다.
    private var quotaHitAt by mutableStateOf(prefs.getLong(QUOTA_KEY, 0L).takeIf { it > 0 })

    // 오늘 한도를 넘어서 실시간 안내가 되지 않는 상태인지. 한도는 날마다 새로 주어지므로 날이 바뀌면 풀린 것으로 본다.
    val quotaExceededToday: Boolean
        get() = quotaHitAt?.let { SeoulTime.isSameDay(Instant.ofEpochMilli(it), Instant.now()) } ?: false

    // 한도는 키마다 따로 세므로, 쓰는 키가 바뀌면 경고를 거둔다.
    fun keyChanged() {
        quotaHitAt = null
        prefs.edit { remove(QUOTA_KEY) }
    }

    // 조회 결과에 따라 한도 경고를 켜고 끈다. `updatedAt`은 마지막으로 조회에 성공한 때다.
    private fun noteQuota(exceeded: Boolean, updatedAt: Instant?) {
        if (exceeded) {
            if (!quotaExceededToday) {
                val now = System.currentTimeMillis()
                quotaHitAt = now
                prefs.edit { putLong(QUOTA_KEY, now) }
            }
        } else {
            val hit = quotaHitAt ?: return
            if (updatedAt != null && updatedAt.toEpochMilli() > hit) keyChanged()
        }
    }

    private companion object {
        const val QUOTA_KEY = "quotaHitAt"
        const val SAVED_TRIP_KEY = "activeTrip"
        const val RIDE_LOG_KEY = "rideLog"
        const val RESTORE_LIMIT = 3 * 3600 * 1000L
    }

    fun removeRecent(station: String) {
        recents = recents - station
        writeList("recentStations", recents)
    }

    fun clearRecents() {
        recents = emptyList()
        writeList("recentStations", recents)
    }

    // 도착역을 골랐을 때. 바로 떠나지 않고 출발 준비 시트를 올려 소요 시간을 보여 주고 경유역·간편 알림을 묻는다.
    fun prepare(destination: String) {
        // 출발역이 없으면 물을 것이 없다. 먼저 출발역을 정하라고 알린다.
        if (departure == null) startTrip(destination) else preparing = destination
    }

    // 떠나지 않고 시트를 닫았을 때. 시트에서 정한 것이 보이지 않는 채로 다음 안내에 남지 않게 지운다.
    fun cancelPrepare() {
        preparing = null
        via = null
        simpleNextTrip = false
    }

    // 출발 준비 시트에서 시작을 눌렀을 때
    fun startPrepared() {
        val destination = preparing ?: return
        preparing = null
        startTrip(destination)
    }

    // 안내를 시작하면 고르게 될 경로. 시작하기 전에 소요 시간과 환승 횟수를 보여 주는 데 쓴다.
    // 역 사이 운행 시간으로만 셈하므로 조회 횟수를 쓰지 않는다. 경로가 없으면 null.
    fun previewRoute(destination: String): RouteOption? {
        val from = departure ?: return null
        // `startTrip`과 같이, 출발역이나 도착역과 같은 경유역은 없는 것으로 본다.
        val key = SubwayLine::transferKey
        val stop = via?.takeUnless { key(it) == key(from) || key(it) == key(destination) }
        return RoutePlanner.preferred(RoutePlanner.options(from, destination, stop), settings.routePreference)
    }

    // 즐겨찾기 경로로 떠나면 고르게 될 경로. 홈의 승차권과 목록에 소요 시간을 적는 데 쓴다.
    // `previewRoute(destination)`처럼 조회 횟수를 쓰지 않는다. 찾은 경로는 `RoutePlanner`가 적어 두므로 홈을 다시 그릴 때마다 불러도 가볍다.
    fun previewRoute(route: FavoriteRoute): RouteOption? =
        RoutePlanner.preferred(RoutePlanner.options(route.from, route.to, route.via), route.preference(settings.routePreference))

    // 저장된 출발역에서 `destination`까지 경로를 찾아 안내를 시작한다.
    override fun startTrip(destination: String) = startTrip(destination, autoPick = false)

    fun startTrip(destination: String, autoPick: Boolean, card: FavoriteRoute? = null, confirmed: Boolean = false) {
        if (tripHidden && trip?.phase != TripTracker.Phase.Arrived && !confirmed) {
            replacement = Replacement(destination, autoPick, card)
            return
        }
        replacement = null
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
        val chosen = RoutePlanner.preferred(options, card?.preference(settings.routePreference) ?: settings.routePreference)
        if (chosen == null) {
            alertMessage = when {
                from == destination -> "출발역과 도착역이 같습니다."
                stop != null -> "${from}에서 ${stop}을(를) 거쳐 ${destination}까지 가는 경로를 찾지 못했습니다."
                else -> "${from}에서 ${destination}까지 가는 경로를 찾지 못했습니다."
            }
            return
        }
        recents = (listOf(destination) + (recents - destination)).take(8)
        writeList("recentStations", recents)
        autoPickTrip = autoPick
        tripCardId = card?.id
        routeOptions = options
        begin(chosen)
    }

    // 안내 화면에서 다른 경로를 골랐을 때. 열차를 타기 전에만 부른다.
    override fun chooseRoute(kind: RouteOption.Kind) {
        if (kind == routeKind) return
        val option = routeOptions.firstOrNull { it.kind == kind } ?: return
        if (tripCardId != null) {
            favorites.firstOrNull { it.id == tripCardId }?.let { chooseFavoriteRoute(it, kind) }
        } else {
            settings.routePreference = kind
        }
        begin(option)
    }

    // 지금 안내가 탈 열차를 스스로 고르며 시작했는지. 열차를 고르기 전에 다른 경로로 바꿔도 이어 가려고 적어 둔다.
    private var autoPickTrip = false
    // 출발역과 도착역이 같은 카드가 여러 장일 수 있어 안내를 시작한 카드만 바꾼다.
    private var tripCardId: String? = null

    private fun begin(option: RouteOption, restoring: TripTracker.Saved? = null) {
        // 이미 열차를 골랐거나 직접 고르겠다고 선택을 푼 뒤에는 다시 스스로 고르지 않는다.
        val previous = trip?.takeUnless { tripHidden }
        if (previous != null && !previous.state.value.autoPick) autoPickTrip = false
        val simple = restoring?.simple ?: previous?.state?.value?.simple ?: simpleNextTrip
        simpleNextTrip = false
        trip?.stop()
        routeKind = option.kind
        val tracker = TripTracker(option.legs, via, service, settings, notifier, viewModelScope, simple = simple, autoPick = restoring == null && autoPickTrip)
        trip = tracker
        showTrip()
        tracker.onUpdate = {
            if (trip === tracker) {
                saveTrip(tracker)
                noteQuota(tracker.quotaExceeded, tracker.lastUpdated)
            }
        }
        tracker.onImportant = { text -> if (settings.voiceGuide) speaker.speak(text, evenWhenSilent = settings.voiceInSilent) }
        restoring?.let(tracker::restore)
        tracker.start()
        syncLive()
    }

    override fun endTrip() {
        trip?.stop()
        trip = null
        tripHidden = false
        replacement = null
        notifier.onForeground = null
        via = null
        prefs.edit { remove(SAVED_TRIP_KEY) }
        syncLive()
        tripCardId = null
        routeOptions = emptyList()
        banner = null
        speaker.stop()
    }

    // 잠금 화면과 알림창의 안내 현황을 지금 상태에 맞춘다. 안내를 시작하고 끝낼 때, 설정을 바꿨을 때, 앱이 다시 떴을 때 부른다.
    // 현황이 떠 있는 동안에는 앱을 내려 둬도 열차 위치를 계속 확인한다.
    fun syncLive() {
        val shown = trip?.takeIf { settings.liveActivity && !it.state.value.simple && it.phase != TripTracker.Phase.Arrived }
        TripLive.tracker.value = shown
        // 내리는 것은 서비스가 스스로 한다.
        if (shown != null) TripService.start(getApplication())
    }

    // 알림이 왔을 때 앱이 화면에 떠 있으면 시스템 알림 대신 화면 위에 잠깐 띄운다.
    private fun showBanner(title: String, body: String) {
        val new = InAppBanner(SystemClock.elapsedRealtimeNanos(), title, body)
        banner = new
        viewModelScope.launch {
            delay(4_000)
            if (banner?.id == new.id) banner = null
        }
    }

    override fun dismissBanner() {
        banner = null
    }

    // MARK: - 안내 저장과 복원

    // 안내 중에 앱이 꺼졌을 때 이어서 안내하려고 저장해 둔다.
    // 저장할 때의 경로도 함께 적어, 역 목록이나 경로 계산이 바뀌어 달라졌으면 복원하지 않는다.
    private fun signature(legs: List<Leg>): String = legs.joinToString("/") { "${it.line.id}|${it.boardName}|${it.destName}|${it.increasing}" }

    // 도착한 안내를 탑승 기록에 한 번만 더한다. 중간에 그만둔 안내는 세지 않는다.
    private fun logRide(tracker: TripTracker) {
        if (loggedTrip === tracker) return
        loggedTrip = tracker
        rideLog = rideLog.adding(tracker.legs, System.currentTimeMillis())
        prefs.edit { putString(RIDE_LOG_KEY, Json.encodeToString(RideLog.serializer(), rideLog)) }
    }

    private fun saveTrip(tracker: TripTracker) {
        if (tracker.phase == TripTracker.Phase.Arrived) {
            prefs.edit { remove(SAVED_TRIP_KEY) }
            logRide(tracker)
            return
        }
        val saved = JSONObject()
            .put("from", tracker.originName)
            .put("to", tracker.destName)
            .put("via", tracker.via ?: JSONObject.NULL)
            .put("kind", routeKind.raw)
            .put("cardId", tripCardId)
            .put("legs", signature(tracker.legs))
            .put("savedAt", System.currentTimeMillis())
            .put("state", Json.encodeToString(TripTracker.Saved.serializer(), tracker.saved))
        prefs.edit { putString(SAVED_TRIP_KEY, saved.toString()) }
    }

    private fun restoreTrip() {
        val raw = prefs.getString(SAVED_TRIP_KEY, null) ?: return
        try {
            val saved = JSONObject(raw)
            // 이보다 오래된 안내는 이미 끝났다고 보고 버린다.
            if (System.currentTimeMillis() - saved.getLong("savedAt") >= RESTORE_LIMIT) throw IllegalStateException()
            val kind = RouteOption.Kind.of(saved.getString("kind")) ?: throw IllegalStateException()
            val stop = if (saved.isNull("via")) null else saved.getString("via")
            val options = RoutePlanner.options(saved.getString("from"), saved.getString("to"), stop)
            val option = options.firstOrNull { it.kind == kind } ?: throw IllegalStateException()
            if (signature(option.legs) != saved.getString("legs")) throw IllegalStateException()
            val state = Json.decodeFromString(TripTracker.Saved.serializer(), saved.getString("state"))
            via = stop
            tripCardId = saved.optString("cardId").ifEmpty { null }
            routeOptions = options
            begin(option, restoring = state)
        } catch (_: Exception) {
            prefs.edit { remove(SAVED_TRIP_KEY) }
        }
    }

    init {
        restoreTrip()
    }

    override fun onCleared() {
        // 화면이 아주 닫혔다. 위치 확인은 여기서 멈추지만, 걸어 둔 예상 시각 알림은 그대로 두어 내릴 때를 알린다.
        TripLive.onEnd = null
        TripLive.tracker.value = null
        speaker.shutdown()
    }
}
