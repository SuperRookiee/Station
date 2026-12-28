package io.github.superrookiee.station.trip

import android.annotation.SuppressLint
import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.graphics.PathParser
import androidx.core.graphics.drawable.IconCompat
import java.lang.ref.WeakReference

// 안내 중 알림 전송. 바로 보내는 알림은 그 자리에서 띄우고, 예상 시각에 울릴 알림은 시스템의 알람에 걸어 둔다.
// 알람에 걸어 둔 것은 앱이 화면에서 내려가 위치 확인이 멈춘 뒤에도 울린다. (`TripAlarmReceiver`가 받아서 띄운다)
//
// 앱이 화면에 떠 있을 때는 시스템 배너 대신 앱이 직접 배너를 그리게 한다. (`onForeground`)
class Notifier(context: Context) : TripNotifying {
    private val app: Context = context.applicationContext
    private val alarms: AlarmManager? = app.getSystemService(AlarmManager::class.java)
    private val main = Handler(Looper.getMainLooper())

    // 앱이 지금 화면에 떠 있는지. 알림을 보낼 때마다 시스템에 묻는다.
    // (화면이 뜬 횟수를 직접 세면, 이 창구가 화면보다 늦게 만들어졌을 때 떠 있는 것을 놓친다)
    private val isForeground: Boolean
        get() {
            val info = ActivityManager.RunningAppProcessInfo()
            ActivityManager.getMyMemoryState(info)
            return info.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
        }

    // 앱이 화면에 떠 있을 때 알림이 오면 메인 스레드에서 불린다. 정해 두면 시스템 배너 대신 앱이 직접 배너를 그린다.
    // (시스템 배너는 앱의 화면 모드가 아니라 기기 설정을 따르기 때문)
    var onForeground: ((title: String, body: String) -> Unit)? = null

    init {
        ensureChannels(app)
        live = WeakReference(this)
    }

    // 사용자가 알림을 켜 두었는지
    val enabled: Boolean get() = NotificationManagerCompat.from(app).areNotificationsEnabled()

    // `after`(초)가 null이면 즉시 보낸다. 같은 `id`로 다시 보내면 이전 예약을 대체한다.
    override fun send(id: String, title: String, body: String, after: Double?) {
        if (after == null) {
            deliver(id, title, body)
            return
        }
        val alarms = alarms ?: return
        val at = SystemClock.elapsedRealtime() + (maxOf(after, 1.0) * 1000).toLong()
        val intent = alarmIntent(app, id, title, body, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        // 내릴 때를 알리는 것이라 제때 울려야 한다. 정확한 알람을 걸 수 없는 기기(Android 12 이상에서 허용하지 않은 경우)에서는
        // 시스템이 조금 늦출 수 있는 알람으로 건다.
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
        try {
            if (exact) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
            }
        } catch (_: SecurityException) {
            alarms.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
        }
    }

    override fun cancel(id: String) {
        val intent = alarmIntent(app, id, "", "", PendingIntent.FLAG_NO_CREATE) ?: return
        alarms?.cancel(intent)
        intent.cancel()
    }

    // 알림 하나를 지금 내보낸다. 앱이 떠 있으면 배너는 앱이 그리고, 시스템에는 소리와 알림 목록의 기록만 남긴다.
    private fun deliver(id: String, title: String, body: String) {
        val handler = onForeground
        if (handler != null && isForeground) {
            if (Looper.myLooper() == Looper.getMainLooper()) handler(title, body) else main.post { handler(title, body) }
            post(app, id, title, body, quiet = true)
        } else {
            post(app, id, title, body, quiet = false)
        }
    }

    companion object {
        // 화면이 꺼져 있어도 위로 떠서 보이는 알림
        private const val CHANNEL_ALERT = "trip-alert"

        // 앱이 떠 있을 때 쓰는, 소리만 나고 위로 뜨지는 않는 알림
        private const val CHANNEL_QUIET = "trip-quiet"

        internal const val ACTION_ALERT = "io.github.superrookiee.station.trip.ALERT"
        internal const val EXTRA_ID = "id"
        internal const val EXTRA_TITLE = "title"
        internal const val EXTRA_BODY = "body"

        // 지금 살아 있는 전송 창구. 알람이 울렸을 때 앱이 떠 있으면 이쪽으로 넘겨 배너를 앱이 그리게 한다.
        private var live: WeakReference<Notifier>? = null

        // 알람이 울렸을 때 `TripAlarmReceiver`가 부른다. 앱이 꺼져 있었다면 시스템 알림으로 바로 띄운다.
        internal fun fire(context: Context, id: String, title: String, body: String) {
            val notifier = live?.get()
            if (notifier != null) {
                notifier.deliver(id, title, body)
            } else {
                ensureChannels(context)
                post(context.applicationContext, id, title, body, quiet = false)
            }
        }

        private fun ensureChannels(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ALERT, "하차·환승 알림", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "내릴 역과 환승역이 가까워지면 알립니다."
                    enableVibration(true)
                },
            )
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_QUIET, "앱을 보고 있을 때의 알림", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "앱이 화면에 떠 있을 때는 배너를 앱이 직접 보여 주고, 소리와 기록만 남깁니다."
                },
            )
        }

        // 알람이 울리면 `TripAlarmReceiver`로 갈 인텐트. 식별자마다 주소를 달리해서 서로 다른 예약으로 다루게 한다.
        private fun alarmIntent(context: Context, id: String, title: String, body: String, flag: Int): PendingIntent? {
            val intent = Intent(context, TripAlarmReceiver::class.java)
                .setAction(ACTION_ALERT)
                .setData(Uri.Builder().scheme("station-alert").authority("trip").appendPath(id).build())
                .putExtra(EXTRA_ID, id)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_BODY, body)
            return PendingIntent.getBroadcast(context, 0, intent, flag or PendingIntent.FLAG_IMMUTABLE)
        }

        // 알림을 눌렀을 때 앱을 연다.
        private fun openApp(context: Context): PendingIntent? {
            val intent = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return null
            intent.putExtra("showTrip", true)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        // 알림은 권한이 있을 때만 보낸다. 없으면 시스템이 버린다.
        @SuppressLint("MissingPermission")
        private fun post(context: Context, id: String, title: String, body: String, quiet: Boolean) {
            val manager = NotificationManagerCompat.from(context)
            if (!manager.areNotificationsEnabled()) return
            val notification = NotificationCompat.Builder(context, if (quiet) CHANNEL_QUIET else CHANNEL_ALERT)
                .setSmallIcon(smallIcon(context))
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
                .setPriority(if (quiet) NotificationCompat.PRIORITY_DEFAULT else NotificationCompat.PRIORITY_HIGH)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setContentIntent(openApp(context))
                .build()
            try {
                // 식별자가 같은 알림(예상 시각 알림)은 앞의 것을 덮어쓴다.
                manager.notify(id, 0, notification)
            } catch (_: SecurityException) {
                // 그 사이에 권한이 거두어졌다.
            }
        }

        private var icon: IconCompat? = null

        // 상태 막대에 뜨는 작은 아이콘: 열차 모양. 그림 파일을 따로 두지 않고 그려서 쓴다. 모양은 Material Icons(Apache License 2.0)의 것이다.
        private fun smallIcon(context: Context): IconCompat {
            icon?.let { return it }
            val size = (24 * context.resources.displayMetrics.density).toInt().coerceAtLeast(24)
            val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            canvas.scale(size / 24f, size / 24f)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
            canvas.drawPath(PathParser.createPathFromPathData(TRAIN_PATH), paint)
            return IconCompat.createWithBitmap(bitmap).also { icon = it }
        }

        private const val TRAIN_PATH =
            "M12,2c-4,0 -8,0.5 -8,4v9.5C4,17.43 5.57,19 7.5,19L6,20.5v0.5h2.23l2,-2H14l2,2h2v-0.5L16.5,19c1.93,0 3.5,-1.57 3.5,-3.5L20,6c0,-3.5 -3.58,-4 -8,-4z" +
                "M7.5,17c-0.83,0 -1.5,-0.67 -1.5,-1.5S6.67,14 7.5,14s1.5,0.67 1.5,1.5S8.33,17 7.5,17zM11,10L6,10L6,6h5v4zM13,10L13,6h5v4h-5z" +
                "M16.5,17c-0.83,0 -1.5,-0.67 -1.5,-1.5s0.67,-1.5 1.5,-1.5 1.5,0.67 1.5,1.5 -0.67,1.5 -1.5,1.5z"
    }
}

// 예상 시각에 걸어 둔 알람이 울리면 불린다. 앱이 꺼져 있어도 시스템이 깨워서 부른다.
class TripAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Notifier.ACTION_ALERT) return
        val id = intent.getStringExtra(Notifier.EXTRA_ID) ?: return
        val title = intent.getStringExtra(Notifier.EXTRA_TITLE) ?: return
        Notifier.fire(context, id, title, intent.getStringExtra(Notifier.EXTRA_BODY) ?: "")
    }
}
