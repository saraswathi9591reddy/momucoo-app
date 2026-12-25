package com.momucoo.momucoo

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.momucoo.momucoo/alarms"
    private val REQ_POST_NOTIFICATIONS = 9001

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ReminderAlarmHelper.ensureChannel(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermissions" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                                PackageManager.PERMISSION_GRANTED
                            if (!granted) {
                                requestPermissions(
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    REQ_POST_NOTIFICATIONS
                                )
                                result.success(false)
                                return@setMethodCallHandler
                            }
                        }
                        ReminderAlarmHelper.ensureChannel(this)
                        result.success(true)
                    }

                    "scheduleAlarm" -> {
                        val id = call.argument<Int>("id") ?: 1001
                        val title = call.argument<String>("title") ?: "Momucoo Alarm"
                        val body = call.argument<String>("body") ?: "Time for your care reminder"
                        val hour = call.argument<Int>("hour") ?: 17
                        val minute = call.argument<Int>("minute") ?: 0
                        val repeatDaily = call.argument<Boolean>("repeatDaily") ?: true
                        val triggerAtArg = call.argument<Number>("triggerAtMillis")?.toLong()
                        val triggerAtMillis = triggerAtArg
                            ?: ReminderAlarmHelper.computeNextTriggerMillis(hour, minute)

                        val scheduledAt = ReminderAlarmHelper.scheduleAlarm(
                            context = this,
                            id = id,
                            title = title,
                            body = body,
                            hour = hour,
                            minute = minute,
                            triggerAtMillis = triggerAtMillis,
                            repeatDaily = repeatDaily,
                            persist = repeatDaily
                        )
                        result.success(scheduledAt)
                    }

                    "cancelAlarm" -> {
                        val id = call.argument<Int>("id") ?: return@setMethodCallHandler result.success(false)
                        ReminderAlarmHelper.cancelAlarm(this, id)
                        result.success(true)
                    }

                    "testAlarmNow" -> {
                        val id = call.argument<Int>("id") ?: 9999
                        val title = call.argument<String>("title") ?: "Momucoo Alarm"
                        val body = call.argument<String>("body") ?: "You should take your iron tablet now."
                        ReminderAlarmHelper.fireNotificationNow(this, id, title, body)
                        result.success(true)
                    }

                    "stopAlarm" -> {
                        val id = call.argument<Int>("id")
                        ReminderAlarmHelper.stopActiveAlarm(this, id)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
