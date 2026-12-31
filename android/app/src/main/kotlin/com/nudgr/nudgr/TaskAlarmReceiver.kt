package com.nudgr.nudgr

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.text.format.DateFormat
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import java.time.ZoneId
import java.util.Date
import java.util.concurrent.Executors

class TaskAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when(intent.action) {
            ACTION, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> Unit
            else -> return
        }
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            StepTrackingService.resume(context)
        }
        val pending = goAsync()
        refresh(context) { pending.finish() }
    }

    companion object {
        private const val ACTION = "com.nudgr.nudgr.UP_NEXT"
        private const val ID = 4244
        private const val CHANNEL = "task_reminders"
        private val worker = Executors.newSingleThreadExecutor()

        fun refresh(context: Context, suspendAlerts: Boolean = false, done: () -> Unit) {
            val app = context.applicationContext
            worker.execute {
                try {
                    update(app, suspendAlerts)
                } catch (error: RuntimeException) {
                    Log.w("Nudgr", "Task notification unavailable: " + error.javaClass.simpleName)
                } finally {
                    done()
                }
            }
        }

        private fun update(context: Context, suspendAlerts: Boolean) {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val alarm = PendingIntent.getBroadcast(context, ID,
                Intent(context, TaskAlarmReceiver::class.java).setAction(ACTION), PendingIntent.FLAG_IMMUTABLE)
            alarms.cancel(alarm)
            val owner = prefs.getString("flutter.local_data_owner_uid", null)
            fun inactive() = owner.isNullOrEmpty() ||
                owner != prefs.getString("flutter.local_data_owner_uid", null) ||
                prefs.getBoolean("flutter.session_ended", false) ||
                prefs.getBoolean("flutter.switching_owner", false)
            if (suspendAlerts || inactive()) {
                manager.cancel(ID)
                return
            }
            val rows = runCatching { JSONArray(RecordVault.open("flutter.tasks", prefs.getString("flutter.tasks", null) ?: "[]")) }
                .getOrElse { manager.cancel(ID); return }
            val zone = ZoneId.systemDefault()
            val tasks = (0 until rows.length()).asSequence().mapNotNull { i ->
                val row = rows.optJSONObject(i) ?: return@mapNotNull null
                if (row.isNull("dueTime")) return@mapNotNull null
                TimedTask.from(row.optString("title"), row.optString("dueTime"),
                    row.optBoolean("isCompleted"), zone)
            }
            val window = TaskWindow.at(tasks, System.currentTimeMillis())
            val next = window.next
            if (next != null) {
                try {
                    if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                        alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
                    } else {
                        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
                    }
                } catch (_: SecurityException) {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
                }
            }
            val remaining = (next ?: 0L) - System.currentTimeMillis()
            if (window.visible.isEmpty() || remaining <= 0 || !manager.areNotificationsEnabled() || inactive()) {
                manager.cancel(ID)
                return
            }
            if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(CHANNEL) == null) {
                manager.createNotificationChannel(NotificationChannel(CHANNEL, "Task reminders",
                    NotificationManager.IMPORTANCE_HIGH))
            }
            val due = window.visible.first().due
            val time = DateFormat.getTimeFormat(context).format(Date(due))
            val body = window.visible.joinToString(" • ", limit = 6) { it.title }
            val open = PendingIntent.getActivity(context, ID, Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE)
            val current = manager.activeNotifications.firstOrNull { it.id == ID }
            if (current != null && current.notification.`when` != due) manager.cancel(ID)
            val notification = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_nudgr_notification)
                .setContentTitle("Up next · " + time)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setContentIntent(open)
                .setWhen(due)
                .setShowWhen(false)
                .setOnlyAlertOnce(true)
                .setTimeoutAfter(remaining)
                .setAutoCancel(true)
                .build()
            try {
                manager.notify(ID, notification)
            } catch (_: SecurityException) {
                manager.cancel(ID)
            }
        }
    }
}
