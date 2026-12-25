package io.github.superrookiee.station

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import android.os.CancellationSignal
import io.github.superrookiee.station.model.StationCoordinates
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume
import kotlin.math.cos
import kotlin.math.sqrt

// 현재 위치에서 가장 가까운 역을 찾는다. 위치는 기기 안에서만 쓰고 어디로도 보내지 않는다.
class LocationFinder(private val context: Context) {
    enum class Failure(val message: String) {
        DENIED("위치 사용이 꺼져 있습니다. 설정에서 스테이션의 위치 접근을 허용해 주세요."),
        UNAVAILABLE("현재 위치를 확인하지 못했습니다. 지하에서는 위치가 잘 잡히지 않을 수 있습니다."),
        TOO_FAR("가까운 곳에 지원하는 역이 없습니다."),
    }

    sealed interface Found {
        data class Station(val name: String) : Found
        data class Failed(val failure: Failure) : Found
    }

    private val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager

    val isAuthorized: Boolean
        get() = permissions.any { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }

    suspend fun nearestStation(): Found {
        if (!isAuthorized) return Found.Failed(Failure.DENIED)
        val location = current() ?: return Found.Failed(Failure.UNAVAILABLE)
        val (name, km) = nearest(location.latitude, location.longitude) ?: return Found.Failed(Failure.TOO_FAR)
        return if (km <= MAX_DISTANCE) Found.Station(name) else Found.Failed(Failure.TOO_FAR)
    }

    // 가까운 순서로 역 몇 곳. 권한을 묻지 않으며, 위치를 모르면 빈 목록.
    suspend fun nearbyStations(count: Int): List<String> {
        if (!isAuthorized) return emptyList()
        val location = current() ?: return emptyList()
        return nearest(location.latitude, location.longitude, count, MAX_DISTANCE)
    }

    // 지금 위치를 한 번 받는다. 지하에서도 잡히는 기지국·와이파이 위치를 먼저 쓰고, 오래 걸리면 그만둔다.
    @Suppress("MissingPermission")
    private suspend fun current(): Location? {
        val enabled = manager.getProviders(true)
        val wanted = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) add(LocationManager.FUSED_PROVIDER)
            add(LocationManager.NETWORK_PROVIDER)
            add(LocationManager.GPS_PROVIDER)
        }
        val provider = wanted.firstOrNull { it in enabled } ?: return null
        val fresh = withTimeoutOrNull(8_000) {
            suspendCancellableCoroutine { continuation ->
                val signal = CancellationSignal()
                continuation.invokeOnCancellation { signal.cancel() }
                try {
                    LocationManagerCompat.getCurrentLocation(manager, provider, signal, ContextCompat.getMainExecutor(context)) {
                        if (continuation.isActive) continuation.resume(it)
                    }
                } catch (_: Exception) {
                    if (continuation.isActive) continuation.resume(null)
                }
            }
        }
        if (fresh != null) return fresh
        // 새로 받지 못했으면 얼마 전에 받아 둔 위치라도 쓴다.
        return try {
            enabled.mapNotNull { manager.getLastKnownLocation(it) }
                .filter { System.currentTimeMillis() - it.time < 5 * 60_000 }
                .maxByOrNull { it.time }
        } catch (_: Exception) {
            null
        }
    }

    companion object {
        val permissions = arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

        // 이보다 먼 역은 "가까운 역"으로 보지 않는다. (km)
        const val MAX_DISTANCE = 2.0

        // 가까운 거리끼리 비교하는 것이라 평면 근사로 충분하다.
        private fun distances(lat: Double, lon: Double): List<Pair<String, Double>> {
            val cosLat = cos(Math.toRadians(lat))
            return StationCoordinates.all.map { (name, c) ->
                val dy = (c.lat - lat) * 111.0
                val dx = (c.lon - lon) * 111.0 * cosLat
                name to sqrt(dx * dx + dy * dy)
            }
        }

        // `km` 안에 있는 역을 가까운 순서로 `count`곳까지.
        fun nearest(lat: Double, lon: Double, count: Int, km: Double): List<String> =
            distances(lat, lon).filter { it.second <= km }.sortedBy { it.second }.take(count).map { it.first }

        fun nearest(lat: Double, lon: Double): Pair<String, Double>? = distances(lat, lon).minByOrNull { it.second }
    }
}
