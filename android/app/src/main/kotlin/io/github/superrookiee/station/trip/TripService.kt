package io.github.superrookiee.station.trip

import android.app.ActivityManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.core.graphics.drawable.IconCompat
import io.github.superrookiee.station.R
import io.github.superrookiee.station.trip.TripTracker.Phase
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.ChronoUnit
import kotlin.math.roundToInt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

// 지금 하는 안내를 화면 밖에서도 볼 수 있게 걸어 두는 곳. 앱이 안내를 시작하고 끝낼 때 맞춰 둔다.
object TripLive {
    // 잠금 화면과 알림창에 보일 안내. 없으면 null.
    val tracker = MutableStateFlow<TripTracker?>(null)

    // 알림의 "안내 종료"를 눌렀을 때 부른다.
    var onEnd: (() -> Unit)? = null
}

// 안내하는 동안 떠 있는 서비스. 두 가지 일을 한다.
//
// - 앱을 내려 두거나 화면을 꺼도 시스템이 앱을 재우지 않게 해서, 열차 위치를 계속 확인하고 실제 위치로 알림을 울리게 한다.
// - 안내 현황을 알림 하나로 띄워 잠금 화면과 알림창에서 보이게 한다. (iOS의 잠금 화면 현황에 해당)
//
// 안내 자체는 `TripTracker`가 하고, 여기서는 그 상태를 지켜보며 알림만 고쳐 쓴다.
class TripService : Service() {
    private var scope: CoroutineScope? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var idleGuard: Job? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_END) {
            // 앱이 살아 있으면 앱이 안내를 끝내고, 그러면 아래의 지켜보기가 서비스도 내린다.
            TripLive.onEnd?.invoke() ?: finish()
            return START_NOT_STICKY
        }
        // 시작해 달라는 부름을 받으면 곧바로 알림을 띄워야 한다. 그사이 안내가 끝났으면 바로 내린다.
        val state = TripLive.tracker.value?.state?.value
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0
        try {
            ServiceCompat.startForeground(this, NOTIFICATION_ID, notification(state?.let(::Shown)), type)
        } catch (_: Exception) {
            // 앱이 화면에 없을 때는 시스템이 시작을 막는다. 다음에 앱이 뜰 때 다시 시작한다.
            finish()
            return START_NOT_STICKY
        }
        if (state == null || state.phase == Phase.Arrived) {
            finish()
            return START_NOT_STICKY
        }
        watch()
        return START_NOT_STICKY
    }

    // 안내 상태를 지켜보며 알림을 고쳐 쓴다. 안내가 끝나거나 도착하면 내린다.
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    private fun watch() {
        if (scope != null) return
        holdAwake()
        val scope = MainScope().also { this.scope = it }
        scope.launch {
            TripLive.tracker
                .flatMapLatest { it?.state ?: flowOf(null) }
                // 예상 시각은 매번 조금씩 달라지므로, 보이는 내용이 같으면 다시 쓰지 않는다.
                .map { state -> state?.takeIf { it.phase != Phase.Arrived }?.let(::Shown) }
                .distinctUntilChanged()
                .collect { shown ->
                    if (shown == null) {
                        finish()
                    } else {
                        getSystemService(NotificationManager::class.java)?.notify(NOTIFICATION_ID, notification(shown))
                        guardIdle(scope, shown.idle)
                    }
                }
        }
    }

    // 탈 열차를 고르지 않은 채 앱을 내려 두면 따라갈 열차가 없는데도 위치 확인만 계속하게 된다.
    // 하루 조회 횟수를 헛되이 쓰지 않도록, 그렇게 한동안 지나면 현황을 내린다. 앱으로 돌아오면 다시 뜬다.
    private fun guardIdle(scope: CoroutineScope, idle: Boolean) {
        if (!idle) {
            idleGuard?.cancel()
            idleGuard = null
        } else if (idleGuard == null) {
            idleGuard = scope.launch {
                do {
                    delay(IDLE_LIMIT)
                } while (isForeground())
                finish()
            }
        }
    }

    private fun isForeground(): Boolean {
        val info = ActivityManager.RunningAppProcessInfo()
        ActivityManager.getMyMemoryState(info)
        return info.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
    }

    // 화면이 꺼져도 위치 확인이 멈추지 않게 기기를 깨워 둔다. 끝내는 것을 놓쳐도 풀리도록 시한을 둔다.
    private fun holdAwake() {
        if (wakeLock != null) return
        wakeLock = getSystemService(PowerManager::class.java)?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "station:trip")?.apply {
            setReferenceCounted(false)
            acquire(AWAKE_LIMIT)
        }
    }

    private fun finish() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        scope?.cancel()
        scope = null
        idleGuard = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    // 알림에 보이는 내용. 이것이 같으면 알림을 다시 쓰지 않는다.
    private data class Shown(
        val title: String,
        val detail: String,
        // 지금 구간의 끝(환승역 또는 도착역)까지 남은 정거장 수
        val stopsLeft: Int?,
        // 최종 도착 예상 시각 (분 단위)
        val arrival: Instant,
        // 구간마다 노선 색과 정거장 수
        val legs: List<Pair<Int, Int>>,
        // 지나온 정거장 수
        val done: Int,
        val lineColor: Int,
        // 따라갈 열차가 없는지 (고르기 전이거나 놓쳤을 때)
        val idle: Boolean,
    ) {
        constructor(state: TripState) : this(
            title = if (state.positionDelayed) "위치 갱신 지연" else state.headline,
            // 알림은 한 줄이 짧아서, 앱 화면보다 줄인 문구를 쓴다.
            detail = if (state.positionDelayed) "차내 역명을 확인하세요" else if (state.recovering) state.subheadline else when (val phase = state.phase) {
                Phase.Arrived -> "안내를 마쳤습니다."
                Phase.Lost -> "앱에서 다른 열차를 골라 주세요."
                is Phase.Riding if phase.stops == 0 -> state.subheadline
                else -> if (state.isLastLeg) {
                    "${state.destName}까지 ${state.stopsToFinal}정거장"
                } else {
                    "${state.leg.destName} 환승 · ${state.destName}까지 ${state.stopsToFinal}정거장"
                }
            },
            stopsLeft = if (state.recovering || state.positionDelayed) null else state.stopsToLegEnd,
            arrival = Instant.now().plusSeconds(state.secondsToFinal.toLong()).plusSeconds(30).truncatedTo(ChronoUnit.MINUTES),
            legs = state.legs.map { (0xFF000000.toInt() or it.line.hex) to it.stops },
            done = state.legs.sumOf { it.stops } - state.stopsToFinal,
            lineColor = 0xFF000000.toInt() or state.leg.line.hex,
            idle = state.phase == Phase.Choosing || state.phase == Phase.Lost ||
                (state.recovering && state.secondsToLegEnd <= 0),
        )
    }

    private fun notification(shown: Shown?): android.app.Notification {
        ensureChannel(this)
        val open = packageManager.getLaunchIntentForPackage(packageName)?.let {
            it.putExtra("showTrip", true)
            it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val end = PendingIntent.getService(
            this, 0, Intent(this, TripService::class.java).setAction(ACTION_END),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_train)
            .setContentTitle(shown?.title ?: "안내 중")
            .setContentText(shown?.detail)
            .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            // Android 16 이상에서는 상태 막대와 잠금 화면에 따로 크게 띄워 달라고 한다. 그보다 낮은 판에서는 보통의 진행 알림으로 보인다.
            .setRequestPromotedOngoing(true)
            .setContentIntent(open)
            .addAction(0, "안내 종료", end)
        if (shown != null) {
            val total = shown.legs.sumOf { it.second }
            builder
                .setSubText("${clock.format(shown.arrival)} 도착 예상")
                .setShortCriticalText(shown.stopsLeft?.let { if (it > 0) "${it}정거장" else "하차" } ?: "예상")
                .setColor(shown.lineColor)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA && total > 0) {
                // 구간마다 노선 색으로 나눈 진행 막대 위를 열차가 지나간다.
                val style = NotificationCompat.ProgressStyle()
                    .setStyledByProgress(true)
                    .setProgressTrackerIcon(IconCompat.createWithResource(this, R.drawable.ic_stat_train))
                shown.legs.filter { it.second > 0 }.forEach { (color, stops) ->
                    style.addProgressSegment(NotificationCompat.ProgressStyle.Segment(stops * STEP).setColor(color))
                }
                builder.setStyle(style.setProgress(shown.done.coerceIn(0, total) * STEP))
            } else if (total > 0) {
                builder.setProgress(total, shown.done.coerceIn(0, total), false)
            }
        }
        return builder.build()
    }

    companion object {
        private const val CHANNEL = "trip-live"
        private const val NOTIFICATION_ID = 7001
        private const val ACTION_END = "io.github.superrookiee.station.trip.END"

        // 진행 막대에서 한 정거장의 길이
        private const val STEP = 100

        // 이보다 오래 깨워 두지는 않는다. 안내를 이어서 복원하는 시한과 같다.
        private const val AWAKE_LIMIT = 3 * 3600 * 1000L

        // 탈 열차를 고르지 않은 채 앱을 내려 두었을 때 현황을 띄워 두는 시간
        private const val IDLE_LIMIT = 10 * 60 * 1000L

        private val clock: DateTimeFormatter = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withZone(ZoneId.systemDefault())

        // 안내를 시작했거나 앱이 다시 떴을 때 부른다. 이미 떠 있으면 아무 일도 없다.
        fun start(context: Context) {
            try {
                ContextCompat.startForegroundService(context, Intent(context, TripService::class.java))
            } catch (_: Exception) {
                // 앱이 화면에 없을 때는 시스템이 시작을 막는다. 다음에 앱이 뜰 때 다시 시작한다.
            }
        }

        // 소리 없이 떠 있기만 하는 알림
        private fun ensureChannel(context: Context) {
            context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(
                NotificationChannel(CHANNEL, "안내 현황", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "안내하는 동안 남은 정거장과 도착 예상 시각을 잠금 화면과 알림창에 보여 줍니다."
                    setShowBadge(false)
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                },
            )
        }
    }
}
