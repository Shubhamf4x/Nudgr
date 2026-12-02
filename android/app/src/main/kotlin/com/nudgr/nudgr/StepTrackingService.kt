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
import android.graphics.Bitmap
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
    private val shoe by lazy {
        val bitmap = Bitmap.createBitmap(128, 128, Bitmap.Config.ARGB_8888)
        val drawable = getDrawable(R.drawable.ic_step_badge)!!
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
            todayKey = today
            steps = 0
            lastCounter = -1
            prefs().edit().putString(PREF_DATE, today).putLong(PREF_STEPS, 0L).remove(PREF_LAST).apply()
            notifySteps(steps, goal)
            MainActivity.stepChannel?.invokeMethod("onDailySteps", listOf(steps, lastCounter))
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
        if (intent?.action == ACTION_STOP) {
            prefs().edit().putBoolean(PREF_STOPPED, true).apply()
            stopSelf()
            return START_NOT_STICKY
        }

        val today = dayFormat.format(Date())
        val saved = prefs().all
        val sameDay = saved[PREF_DATE] == today
        if (!registered || todayKey != today) {
            steps = if (sameDay) (saved[PREF_STEPS] as? Number)?.toInt() ?: 0 else 0
            lastCounter = if (sameDay) (saved[PREF_LAST] as? Number)?.toInt() ?: -1 else -1
            todayKey = today
        }
        if (intent?.getStringExtra("date") == today) {
            val localSteps = intent.getIntExtra("steps", 0)
            steps = maxOf(steps, localSteps)
        }
        goal = intent?.getIntExtra(EXTRA_GOAL, 10000) ?: (saved[PREF_GOAL] as? Number)?.toInt() ?: 10000
        prefs().edit().putLong(PREF_GOAL, goal.toLong()).apply()
        val notification = buildNotification(steps, goal)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        if (!registered) {
            sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
            val sensor = sensorManager?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
            registered = sensor != null && sensorManager?.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL) == true
            if (!registered) {
                MainActivity.stepChannel?.invokeMethod("trackingUnavailable", null)
                stopSelf()
                return START_NOT_STICKY
            }
        }
        MainActivity.stepChannel?.invokeMethod("onDailySteps", listOf(steps, lastCounter))
        return START_STICKY
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event?.sensor?.type != Sensor.TYPE_STEP_COUNTER) return
        val cumulative = event.values.firstOrNull()?.toInt() ?: return

        val today = dayFormat.format(Date())
        val next = DailyCounter.advance(steps, lastCounter, cumulative, today == todayKey)
        val changed = next != steps || today != todayKey
        todayKey = today
        lastCounter = cumulative
        steps = next
        prefs().edit().putLong(PREF_STEPS, steps.toLong()).putLong(PREF_LAST, cumulative.toLong())
            .putString(PREF_DATE, today).apply()
        if (changed) notifySteps(steps, goal)
        MainActivity.stepChannel?.invokeMethod("onDailySteps", listOf(steps, cumulative))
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
        return builder
            .setContentTitle(resources.getQuantityString(R.plurals.daily_step_count, steps, steps))
            .setContentText(getString(R.string.daily_step_target, goal))
            .setSmallIcon(R.drawable.ic_step)
            .setLargeIcon(shoe)
            .setContentIntent(openApp)
            .setShowWhen(false)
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
        const val ACTION_STOP = "com.nudgr.nudgr.STOP_STEP_TRACKING"
        const val PREF_LAST = "flutter.step_fg_last_counter"
        const val PREF_GOAL = "flutter.step_fg_goal"
        const val EXTRA_GOAL = "goal"

        const val PREF_STEPS = "flutter.step_fg_steps"
        const val PREF_BASELINE = "flutter.step_fg_baseline"
        const val PREF_DATE = "flutter.step_fg_date"
        const val PREF_UPDATED = "flutter.step_fg_updated"
        const val PREF_STOPPED = "flutter.step_fg_stopped"


    }
}
