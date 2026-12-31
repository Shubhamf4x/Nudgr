package com.nudgr.nudgr

import androidx.core.content.edit
import androidx.core.net.toUri
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val STEP_CHANNEL = "com.nudgr.nudgr/step_counter"
    private var methodChannel: MethodChannel? = null
    private var permissionResult: MethodChannel.Result? = null

    companion object {
        var stepChannel: MethodChannel? = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "com.nudgr.nudgr/records",
            io.flutter.plugin.common.StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            try {
                val records = call.arguments as Map<*, *>
                result.success(records.mapValues { (key, value) ->
                    when (call.method) {
                        "seal" -> RecordVault.seal(key as String, value as String)
                        "open" -> RecordVault.open(key as String, value as String)
                        else -> error("Unknown operation")
                    }
                })
            } catch (_: Exception) {
                result.error("storage", "Cannot access private records", null)
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.nudgr.nudgr/tasks")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh", "suspend" -> TaskAlarmReceiver.refresh(this, call.method == "suspend") {
                        runOnUiThread { result.success(null) }
                    }
                    else -> result.notImplemented()
                }
            }

        val sensorManager = getSystemService(SENSOR_SERVICE) as SensorManager

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, STEP_CHANNEL)
        stepChannel = methodChannel
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSensorAvailable" -> {
                    result.success(packageManager.hasSystemFeature(PackageManager.FEATURE_SENSOR_STEP_COUNTER) ||
                        sensorManager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null ||
                        sensorManager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR) != null)
                }
                "activityPermissionBlocked" -> {
                    result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                        getPreferences(MODE_PRIVATE).getBoolean("activityDenied", false) &&
                        ContextCompat.checkSelfPermission(this, Manifest.permission.ACTIVITY_RECOGNITION) != PackageManager.PERMISSION_GRANTED &&
                        !ActivityCompat.shouldShowRequestPermissionRationale(this, Manifest.permission.ACTIVITY_RECOGNITION))
                }
                "requestActivityPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else {
                            if (permissionResult == null) {
                                permissionResult = result
                                ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), 1001)
                            } else result.error("pending", "Permission request already open", null)
                        }
                    } else {
                        result.success(true)
                    }
                }
                "isActivityPermissionGranted" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        result.success(ContextCompat.checkSelfPermission(this, Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED)
                    } else {
                        result.success(true)
                    }
                }
                "notificationVisible" -> {
                    val manager = getSystemService(android.app.NotificationManager::class.java)
                    val enabled = androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled()
                    val blocked = Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(StepTrackingService.CHANNEL_ID)?.importance == android.app.NotificationManager.IMPORTANCE_NONE
                    result.success(enabled && !blocked)
                }
                "openNotificationSettings" -> {
                    val settings = if (Build.VERSION.SDK_INT >= 26 && androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled() && getSystemService(android.app.NotificationManager::class.java).getNotificationChannel(StepTrackingService.CHANNEL_ID) != null) {
                        Intent(android.provider.Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName).putExtra(android.provider.Settings.EXTRA_CHANNEL_ID, StepTrackingService.CHANNEL_ID)
                    } else Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, "package:$packageName".toUri())
                    startActivity(settings)
                    result.success(null)
                }
                "startForegroundTracking" -> {

                    val goal = call.argument<Int>("goal") ?: 10000
                    val intent = Intent(this, StepTrackingService::class.java)
                        .putExtra("steps", call.argument<Int>("steps") ?: 0)
                        .putExtra("date", call.argument<String>("date"))
                        .putExtra(StepTrackingService.EXTRA_GOAL, goal)
                    ContextCompat.startForegroundService(this, intent)
                    result.success(null)
                }
                "stopForegroundTracking" -> {
                    getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE).edit { remove(StepTrackingService.PREF_LAST) }
                    stopService(Intent(this, StepTrackingService::class.java))
                    result.success(null)
                }
                "sendNotification" -> {
                    val title = call.argument<String>("title") ?: ""
                    val body = call.argument<String>("body") ?: ""
                    StepTrackingService.sendGoalAlert(this, title, body)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1001) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (grantResults.isNotEmpty()) {
                getPreferences(MODE_PRIVATE).edit { putBoolean("activityDenied", !granted) }
            }
            permissionResult?.success(granted)
            permissionResult = null
        }
    }

    override fun onDestroy() {
        if (stepChannel === methodChannel) stepChannel = null
        permissionResult?.success(false)
        permissionResult = null
        super.onDestroy()
    }
}
