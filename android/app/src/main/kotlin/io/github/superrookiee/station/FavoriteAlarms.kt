package io.github.superrookiee.station

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.StationDirectory
import java.time.ZonedDateTime
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

// 즐겨찾기 경로의 알림. 정해 둔 요일·시각에 알림을 울리고, 누르면 그 경로로 안내를 시작한다.
//
// 시스템에는 매주 되풀이하는 정확한 알람이 없어서, 경로마다 다음에 울릴 때 하나만 걸어 두고 울릴 때마다 그다음 것을 다시 건다.
// 기기를 껐다 켜면 걸어 둔 알람이 지워지므로 그때도 다시 건다. (`FavoriteAlarmReceiver`)
object FavoriteAlarms {
    internal const val ACTION_FIRE = "io.github.superrookiee.station.FAVORITE"

    // 알림을 눌러 앱을 열 때, 어느 경로인지 담아 보내는 이름
    const val EXTRA_FAVORITE = "favorite"
    const val ROUTES_KEY = "favoriteRoutes"
    private const val SCHEDULED_KEY = "favoriteAlarmIds"
    private const val CHANNEL = "favorite"

    private fun prefs(context: Context) = context.getSharedPreferences("station", Context.MODE_PRIVATE)

    // 저장해 둔 즐겨찾기 경로를 읽는다. 앱이 꺼진 채로 알람이 울렸을 때도 쓴다. 저장된 적이 없으면 null.
    fun stored(context: Context): List<FavoriteRoute>? {
        val raw = prefs(context).getString(ROUTES_KEY, null) ?: return null
        return try {
            Json.decodeFromString(ListSerializer(FavoriteRoute.serializer()), raw)
                .filter { StationDirectory.contains(it.from) && StationDirectory.contains(it.to) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    // 걸어 둔 알람을 지금의 경로들에 맞춘다. 경로를 고치거나 지웠을 때, 알람이 울린 뒤, 기기를 켰을 때 부른다.
    fun sync(context: Context, routes: List<FavoriteRoute> = stored(context) ?: emptyList(), now: ZonedDateTime = ZonedDateTime.now()) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        // 지운 경로의 알람도 거둘 수 있게, 걸어 둔 경로의 이름을 적어 둔다.
        val before = prefs(context).getStringSet(SCHEDULED_KEY, emptySet()) ?: emptySet()
        val scheduled = HashSet<String>()
        for (id in before + routes.map { it.id }) {
            val route = routes.firstOrNull { it.id == id }
            val at = route?.let { next(it, now) }
            if (at == null) {
                intent(context, id, PendingIntent.FLAG_NO_CREATE)?.let {
                    alarms.cancel(it)
                    it.cancel()
                }
                continue
            }
            val intent = intent(context, id, PendingIntent.FLAG_UPDATE_CURRENT) ?: continue
            scheduled.add(id)
            val millis = at.toInstant().toEpochMilli()
            // 정확한 알람을 걸 수 없는 기기(Android 12 이상에서 허용하지 않은 경우)에서는 시스템이 조금 늦출 수 있는 알람으로 건다.
            val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
            try {
                if (exact) {
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, intent)
                } else {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, intent)
                }
            } catch (_: SecurityException) {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, intent)
            }
        }
        prefs(context).edit().putStringSet(SCHEDULED_KEY, scheduled).apply()
    }

    // `after` 뒤로 그 경로의 알림이 처음 울릴 때. 알림을 꺼 두었거나 고른 요일이 없으면 null.
    fun next(route: FavoriteRoute, after: ZonedDateTime): ZonedDateTime? {
        if (!route.alarm || route.weekdays.isEmpty()) return null
        for (offset in 0L..7L) {
            val day = after.toLocalDate().plusDays(offset)
            // 요일은 달력 기준 1(일요일)…7(토요일)로 적어 둔다.
            if (day.dayOfWeek.value % 7 + 1 !in route.weekdays) continue
            val at = day.atTime(route.hour, route.minute).atZone(after.zone)
            if (at.isAfter(after)) return at
        }
        return null
    }

    private fun intent(context: Context, id: String, flag: Int): PendingIntent? {
        val intent = Intent(context, FavoriteAlarmReceiver::class.java)
            .setAction(ACTION_FIRE)
            .setData(Uri.Builder().scheme("station-favorite").authority("alarm").appendPath(id).build())
            .putExtra(EXTRA_FAVORITE, id)
        return PendingIntent.getBroadcast(context, 0, intent, flag or PendingIntent.FLAG_IMMUTABLE)
    }

    // 알람이 울렸을 때 알림을 띄운다. 알림은 권한이 있을 때만 보낸다.
    @SuppressLint("MissingPermission")
    internal fun notify(context: Context, route: FavoriteRoute) {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) return
        context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(
            NotificationChannel(CHANNEL, "즐겨찾기 경로 알림", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "즐겨찾기 경로에 정해 둔 요일과 시각을 알립니다."
            },
        )
        // 누르면 앱을 열고 그 경로로 안내를 시작한다.
        val open = Intent(context, MainActivity::class.java)
            .setData(Uri.Builder().scheme("station-favorite").authority("open").appendPath(route.id).build())
            .putExtra(EXTRA_FAVORITE, route.id)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val body = "${route.title} · 눌러서 안내를 시작하세요."
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_train)
            .setContentTitle("출발할 시간입니다")
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .build()
        try {
            manager.notify("favorite-${route.id}", 0, notification)
        } catch (_: SecurityException) {
            // 그 사이에 권한이 거두어졌다.
        }
    }
}

// 즐겨찾기 경로의 알람이 울렸을 때, 그리고 걸어 둔 알람이 지워지거나 어긋났을 때(기기를 켬, 시각·시간대를 바꿈, 앱을 새로 깖) 불린다.
class FavoriteAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val routes = FavoriteAlarms.stored(context) ?: emptyList()
        if (intent.action == FavoriteAlarms.ACTION_FIRE) {
            val id = intent.getStringExtra(FavoriteAlarms.EXTRA_FAVORITE)
            routes.firstOrNull { it.id == id && it.alarm }?.let { FavoriteAlarms.notify(context, it) }
        }
        FavoriteAlarms.sync(context, routes)
    }
}
