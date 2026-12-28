package io.github.superrookiee.station.trip

import io.github.superrookiee.station.model.RouteOption

// 앱 안에서 그리는 알림 배너 한 장. 같은 글이 거듭 와도 새 배너로 알아보도록 `id`를 매번 다르게 준다.
data class InAppBanner(val id: Long, val title: String, val body: String)

// 안내 화면이 앱에 묻고 시키는 것들. 화면은 앱의 상태를 직접 쥐지 않고 이 창구로만 드나든다.
//
// 값을 돌려주는 것들은 화면이 지켜볼 수 있어야 한다. `mutableStateOf`처럼 Compose가 읽은 것을 아는 상태에서 꺼내 준다.
interface TripHost {
    // 지금 안내의 출발·도착역으로 고를 수 있는 경로들. 하나뿐이면 고를 것이 없다.
    val routeOptions: List<RouteOption>

    // 지금 안내 중인 경로
    val routeKind: RouteOption.Kind

    // 거쳐 갈 역. 바꾼 뒤에 `startTrip`을 부르면 새 경로로 안내한다.
    var via: String?

    // 지금 화면 위에 떠 있는 알림 배너. 몇 초 뒤에 거두는 것은 앱이 한다.
    val banner: InAppBanner?

    // 사용자가 알림을 꺼 두어 하차 알림이 울리지 않는 상태
    val notificationsDenied: Boolean

    // 안내를 시작할 때 알림 권한을 물어야 하는지 (Android 13 이상에서, 아직 묻지 않았을 때)
    val shouldAskNotifications: Boolean

    // 쓸 키가 없어 공개 샘플 키로 받는 중인지 (노선당 5대 제한)
    val usesSampleKey: Boolean

    // 안내 화면이 떠 있는 동안 화면이 꺼지지 않게 할지
    val keepAwake: Boolean
    val alightStopsBefore: Int

    // 출발역을 바꾼다. 바꾼 뒤에 `startTrip`을 부르면 새 경로로 안내한다.
    fun changeDeparture(station: String)

    // 저장된 출발역에서 `destination`까지 경로를 찾아 안내를 (다시) 시작한다.
    fun startTrip(destination: String)

    // 안내 화면에서 다른 경로를 골랐을 때. 열차를 타기 전에만 부른다.
    fun chooseRoute(kind: RouteOption.Kind)

    fun showHome()

    // 안내를 끝내고 화면을 닫는다.
    fun endTrip()

    // 그 경로가 즐겨찾기에 있는지, 그리고 넣거나 빼기.
    fun isFavorite(from: String, to: String, via: String?): Boolean

    fun toggleFavorite(from: String, to: String, via: String?)

    fun dismissBanner()

    // 알림이 켜져 있는지 다시 확인한다. 앱으로 돌아올 때마다 부른다.
    fun refreshNotificationStatus()

    // 알림 권한을 물은 뒤에 부른다.
    fun notificationsAsked()
}
