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
import io.github.superrookiee.station.model.Commute
import io.github.superrookiee.station.model.StationDirectory
import java.time.ZonedDateTime
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

// 출근·퇴근 알림. 정해 둔 요일·시각에 "출근 시간입니다" 알림을 울리고, 누르면 그 경로로 안내를 시작한다.
//
// 시스템에는 매주 되풀이하는 정확한 알람이 없어서, 경로마다 다음에 울릴 때 하나만 걸어 두고 울릴 때마다 그다음 것을 다시 건다.
// 기기를 껐다 켜면 걸어 둔 알람이 지워지므로 그때도 다시 건다. (`CommuteAlarmReceiver`)
object CommuteAlarms {
    internal const val ACTION_FIRE = "io.github.superrookiee.station.COMMUTE"

    // 알림을 눌러 앱을 열 때, 어느 경로인지 담아 보내는 이름
    const val EXTRA_COMMUTE = "commute"
    private const val CHANNEL = "commute"

    // 저장해 둔 출퇴근 경로를 읽는다. 앱이 꺼진 채로 알람이 울렸을 때도 쓴다.
    fun stored(context: Context): List<Commute> {
        val raw = context.getSharedPreferences("station", Context.MODE_PRIVATE).getString("commutes", null) ?: return emptyList()
        return try {
            Json.decodeFromString(ListSerializer(Commute.serializer()), raw)
                .filter { StationDirectory.contains(it.from) && StationDirectory.contains(it.to) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    // 걸어 둔 알람을 지금의 경로들에 맞춘다. 경로를 고치거나 지웠을 때, 알람이 울린 뒤, 기기를 켰을 때 부른다.
    fun sync(context: Context, commutes: List<Commute> = stored(context), now: ZonedDateTime = ZonedDateTime.now()) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        for (kind in Commute.Kind.entries) {
            val commute = commutes.firstOrNull { it.kind == kind }
            val at = commute?.let { next(it, now) }
            if (at == null) {
                intent(context, kind, PendingIntent.FLAG_NO_CREATE)?.let {
                    alarms.cancel(it)
                    it.cancel()
                }
                continue
            }
            val intent = intent(context, kind, PendingIntent.FLAG_UPDATE_CURRENT) ?: continue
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
    }

    // `after` 뒤로 그 경로의 알림이 처음 울릴 때. 알림을 꺼 두었거나 고른 요일이 없으면 null.
    fun next(commute: Commute, after: ZonedDateTime): ZonedDateTime? {
        if (!commute.alarm || commute.weekdays.isEmpty()) return null
        for (offset in 0L..7L) {
            val day = after.toLocalDate().plusDays(offset)
            // 요일은 달력 기준 1(일요일)…7(토요일)로 적어 둔다.
            if (day.dayOfWeek.value % 7 + 1 !in commute.weekdays) continue
            val at = day.atTime(commute.hour, commute.minute).atZone(after.zone)
            if (at.isAfter(after)) return at
        }
        return null
    }

    private fun intent(context: Context, kind: Commute.Kind, flag: Int): PendingIntent? {
        val id = if (kind == Commute.Kind.WORK) "work" else "home"
        val intent = Intent(context, CommuteAlarmReceiver::class.java)
            .setAction(ACTION_FIRE)
            .setData(Uri.Builder().scheme("station-commute").authority("alarm").appendPath(id).build())
            .putExtra(EXTRA_COMMUTE, id)
        return PendingIntent.getBroadcast(context, 0, intent, flag or PendingIntent.FLAG_IMMUTABLE)
    }

    // 알람이 울렸을 때 알림을 띄운다. 알림은 권한이 있을 때만 보낸다.
    @SuppressLint("MissingPermission")
    internal fun notify(context: Context, commute: Commute) {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) return
        context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(
            NotificationChannel(CHANNEL, "출퇴근 알림", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "정해 둔 요일과 시각에 출근·퇴근 시간을 알립니다."
            },
        )
        // 누르면 앱을 열고 그 경로로 안내를 시작한다.
        val open = Intent(context, MainActivity::class.java)
            .setData(Uri.Builder().scheme("station-commute").authority("open").appendPath(commute.id).build())
            .putExtra(EXTRA_COMMUTE, commute.id)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val body = "${commute.from} → ${commute.to} · 눌러서 안내를 시작하세요."
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_train)
            .setContentTitle("${commute.kind.title} 시간입니다")
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .build()
        try {
            manager.notify("commute-${commute.id}", 0, notification)
        } catch (_: SecurityException) {
            // 그 사이에 권한이 거두어졌다.
        }
    }
}

// 출퇴근 알람이 울렸을 때, 그리고 걸어 둔 알람이 지워지거나 어긋났을 때(기기를 켬, 시각·시간대를 바꿈, 앱을 새로 깖) 불린다.
class CommuteAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val commutes = CommuteAlarms.stored(context)
        if (intent.action == CommuteAlarms.ACTION_FIRE) {
            val id = intent.getStringExtra(CommuteAlarms.EXTRA_COMMUTE)
            commutes.firstOrNull { it.id == id && it.alarm }?.let { CommuteAlarms.notify(context, it) }
        }
        CommuteAlarms.sync(context, commutes)
    }
}
