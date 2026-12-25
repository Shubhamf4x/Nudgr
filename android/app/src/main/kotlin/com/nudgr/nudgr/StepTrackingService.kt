package com.nudgr.nudgr

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.IBinder
import androidx.core.content.edit
import androidx.core.graphics.createBitmap
import android.graphics.Canvas
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class StepTrackingService : Service(), SensorEventListener {

    private var sensorManager: SensorManager? = null
    private var registered = false
    private var steps = 0
    private var lastCounter = -1
    private var goal = 10000
    private var todayKey = ""
    private var active = 0
    private var lastMinute = -1L
    private var lastEvent = -1L
    private var hours = IntArray(24)
    private val boot by lazy { android.provider.Settings.Global.getInt(contentResolver, android.provider.Settings.Global.BOOT_COUNT, -1) }

    private fun openDay(date: String) {
        todayKey = date
        val record = prefs().getString("flutter.step_day_$date", null)?.split(",")?.map { it.toLongOrNull() ?: 0 }
        steps = record?.getOrNull(0)?.toInt() ?: 0
        active = record?.getOrNull(1)?.toInt() ?: 0
        lastMinute = record?.getOrNull(2) ?: -1L
        hours = IntArray(24) { record?.getOrNull(it + 3)?.toInt() ?: 0 }
    }

    private fun publish(notify: Boolean = true) {
        prefs().edit {
            putLong(PREF_STEPS, steps.toLong())
            putLong(PREF_LAST, lastCounter.toLong())
            putLong(PREF_BOOT, boot.toLong())
            putString(PREF_DATE, todayKey)
            putString("flutter.step_day_$todayKey", "$steps,$active,$lastMinute," + hours.joinToString(","))
        }
        if (todayKey == dayFormat.format(Date()) && notify) notifySteps(steps, goal)
        if (notify) alertGoal()
        MainActivity.stepChannel?.invokeMethod("onDailySteps", listOf(steps, lastCounter, todayKey, active, hours.copyOf()))
    }

    private fun alertGoal() {
        val today = dayFormat.format(Date())
        if (MainActivity.stepChannel != null || todayKey != today) return
        if (!prefs().getBoolean("flutter.step_notifications_enabled", true)) return
        if (!DailyCounter.goalReached(steps, goal, today, prefs().getString(PREF_ALERTED, null))) return
        prefs().edit { putString(PREF_ALERTED, today) }
        sendGoalAlert(this, "Nudgr Steps", "Daily step goal reached! $goal steps today.")
    }

    private val dove by lazy {
        val bitmap = createBitmap(128, 128)
        val drawable = getDrawable(R.drawable.nudgr_icon)!!
        drawable.setBounds(0, 0, bitmap.width, bitmap.height)
        drawable.draw(Canvas(bitmap))
        bitmap
    }
    private val dayFormat = SimpleDateFormat("yyyy-MM-dd", Locale.US)

    private val dateReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            dayFormat.timeZone = java.util.TimeZone.getDefault()
            val today = dayFormat.format(Date())
            if (todayKey.isEmpty() || today == todayKey) return
            openDay(today)
            publish()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannel()
        registerReceiver(dateReceiver, android.content.IntentFilter().apply {
            addAction(Intent.ACTION_DATE_CHANGED)
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
        })
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val today = dayFormat.format(Date())
        val saved = prefs().all
        val sameDay = saved[PREF_DATE] == today
        if (!registered || todayKey != today) {
            openDay(today)
            if (sameDay) steps = maxOf(steps, (saved[PREF_STEPS] as? Number)?.toInt() ?: 0)
            if (!registered) {
                val savedBoot = (saved[PREF_BOOT] as? Number)?.toInt()
                lastCounter = DailyCounter.baseline(
                    (saved[PREF_LAST] as? Number)?.toInt(), sameDay, savedBoot, boot
                )
            }
        }
        if (intent?.getStringExtra("date") == today) {
            val localSteps = intent.getIntExtra("steps", 0)
            steps = maxOf(steps, localSteps)
        }
        goal = intent?.getIntExtra(EXTRA_GOAL, 10000) ?: (saved[PREF_GOAL] as? Number)?.toInt() ?: 10000
        prefs().edit { putLong(PREF_GOAL, goal.toLong()) }
        val notification = buildNotification(steps, goal)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (error: RuntimeException) {
            android.util.Log.w("Nudgr", "Step tracking unavailable: " + error.javaClass.simpleName)
            MainActivity.stepChannel?.invokeMethod("trackingUnavailable", null)
            stopSelf()
            return START_NOT_STICKY
        }
        if (!registered) {
            sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
            val manager = sensorManager!!
            val sensors = listOfNotNull(
                manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER, true),
                manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER),
                manager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR, true),
                manager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR)
            ).distinct()
            registered = sensors.any { sensor ->
                try {
                    manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL, 0)
                } catch (_: SecurityException) {
                    false
                }
            }
            if (!registered) {
                MainActivity.stepChannel?.invokeMethod("trackingUnavailable", null)
                stopSelf()
                return START_NOT_STICKY
            }
        }
        publish(notify = false)
        return START_STICKY
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || event.timestamp <= lastEvent) return
        val value = event.values.firstOrNull() ?: return
        if (!value.isFinite() || value < 0) return
        val delta = when (event.sensor.type) {
            Sensor.TYPE_STEP_COUNTER -> {
                val reading = value.toInt()
                if (reading < lastCounter) return
                val change = DailyCounter.delta(lastCounter, reading)
                lastCounter = reading
                change
            }
            Sensor.TYPE_STEP_DETECTOR -> {
                if (value != 1f) return
                lastCounter = -1
                1
            }
            else -> return
        }
        lastEvent = event.timestamp
        val stamp = System.currentTimeMillis() - (android.os.SystemClock.elapsedRealtimeNanos() - event.timestamp) / 1_000_000
        val day = dayFormat.format(Date(stamp))
        val today = dayFormat.format(Date())
        if (day != todayKey) openDay(day)
        if (delta > 0) {
            steps += delta
            val minute = stamp / 60000
            if (minute != lastMinute) active++
            lastMinute = minute
            val calendar = java.util.Calendar.getInstance().apply { timeInMillis = stamp }
            hours[calendar.get(java.util.Calendar.HOUR_OF_DAY)] += delta
        }
        publish()
        if (todayKey != today) {
            openDay(today)
            publish()
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    override fun onDestroy() {
        if (registered) {
            sensorManager?.unregisterListener(this)
            registered = false
        }
        unregisterReceiver(dateReceiver)
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private fun prefs() = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Step Tracking",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Shows your daily step progress"
                setShowBadge(false)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(steps: Int, goal: Int): Notification {
        val openApp = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        if (Build.VERSION.SDK_INT >= 31) builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return builder
            .setContentTitle(resources.getQuantityString(R.plurals.daily_step_count, steps, steps))
            .setContentText(getString(R.string.daily_step_target, goal))
            .setSmallIcon(R.drawable.ic_nudgr_notification)
            .setLargeIcon(dove)
            .setContentIntent(openApp)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
    }

    private fun notifySteps(steps: Int, goal: Int) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIFICATION_ID, buildNotification(steps, goal))
    }

    companion object {
        const val CHANNEL_ID = "step_tracking"
        const val NOTIFICATION_ID = 4242
        const val PREF_LAST = "flutter.step_fg_last_counter"
        const val PREF_GOAL = "flutter.step_fg_goal"
        const val EXTRA_GOAL = "goal"

        const val PREF_STEPS = "flutter.step_fg_steps"
        const val PREF_BOOT = "flutter.step_fg_boot"
        const val PREF_DATE = "flutter.step_fg_date"
        const val PREF_ALERTED = "flutter.step_goal_notification_date"

        fun resume(context: Context) {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
                androidx.core.content.ContextCompat.checkSelfPermission(context,
                    android.Manifest.permission.ACTIVITY_RECOGNITION) == android.content.pm.PackageManager.PERMISSION_GRANTED
            if (!DailyCounter.shouldResume(
                    prefs.getString("flutter.local_data_owner_uid", null),
                    prefs.getBoolean("flutter.session_ended", false),
                    prefs.getBoolean("flutter.switching_owner", false),
                    prefs.contains(PREF_LAST), allowed)) return
            try {
                androidx.core.content.ContextCompat.startForegroundService(context,
                    Intent(context, StepTrackingService::class.java))
            } catch (error: RuntimeException) {
                android.util.Log.w("Nudgr", "Step tracking unavailable: " + error.javaClass.simpleName)
            }
        }

        fun sendGoalAlert(context: Context, title: String, body: String) {
            val manager = context.getSystemService(NotificationManager::class.java)
            val channel = "step_goals"
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(NotificationChannel(channel, "Step goals",
                    NotificationManager.IMPORTANCE_DEFAULT))
            }
            if (!androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()) return
            manager.notify(4243, androidx.core.app.NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_nudgr_notification).setContentTitle(title).setContentText(body)
                .setAutoCancel(true).build())
        }

    }
}
