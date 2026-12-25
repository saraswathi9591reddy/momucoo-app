package com.momucoo.momucoo

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.tts.TextToSpeech
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

object ReminderAlarmHelper {
    const val CHANNEL_ID = "momucoo_alarm_channel_v2"
    private const val CHANNEL_NAME = "Momucoo Care Alarms"
    private const val CHANNEL_DESC = "Exact-time alarm notifications with sound and voice for medicines & water"
    private const val PREFS_NAME = "momucoo_native_alarms"

    const val EXTRA_ID = "alarm_id"
    const val EXTRA_TITLE = "alarm_title"
    const val EXTRA_BODY = "alarm_body"
    const val EXTRA_HOUR = "alarm_hour"
    const val EXTRA_MINUTE = "alarm_minute"
    const val EXTRA_REPEAT_DAILY = "alarm_repeat_daily"
    const val ACTION_STOP_ALARM = "com.momucoo.momucoo.ACTION_STOP_ALARM"

    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeRingtone: Ringtone? = null
    private var activeVibrator: Vibrator? = null
    private var activeTts: TextToSpeech? = null
    private var autoStopRunnable: Runnable? = null

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = nm.getNotificationChannel(CHANNEL_ID)
            if (existing != null) return

            val alarmUri = getAlarmUri()
            val audioAttrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = CHANNEL_DESC
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 500, 250, 500, 250, 500)
                enableLights(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setBypassDnd(true)
                setSound(alarmUri, audioAttrs)
            }
            nm.createNotificationChannel(channel)
        }
    }

    private fun getAlarmUri() =
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

    fun computeNextTriggerMillis(hour: Int, minute: Int, forceTomorrow: Boolean = false): Long {
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (forceTomorrow || cal.timeInMillis <= System.currentTimeMillis() + 1000L) {
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }
        return cal.timeInMillis
    }

    fun scheduleAlarm(
        context: Context,
        id: Int,
        title: String,
        body: String,
        hour: Int,
        minute: Int,
        triggerAtMillis: Long,
        repeatDaily: Boolean = true,
        persist: Boolean = true
    ): Long {
        ensureChannel(context)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        val intent = Intent(context, ReminderAlarmReceiver::class.java).apply {
            putExtra(EXTRA_ID, id)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body)
            putExtra(EXTRA_HOUR, hour)
            putExtra(EXTRA_MINUTE, minute)
            putExtra(EXTRA_REPEAT_DAILY, repeatDaily)
        }

        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val showIntent = PendingIntent.getActivity(
            context,
            id + 50000,
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        try {
            // Exact AlarmClock API (same mechanism used by Clock apps; works in Doze & locked screen)
            val info = AlarmManager.AlarmClockInfo(triggerAtMillis, showIntent)
            alarmManager.setAlarmClock(info, pendingIntent)
        } catch (_: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            }
        }

        if (persist && repeatDaily) {
            saveAlarmRecord(context, id, title, body, hour, minute, triggerAtMillis)
        }

        return triggerAtMillis
    }

    fun cancelAlarm(context: Context, id: Int) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, ReminderAlarmReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager.cancel(pendingIntent)
        pendingIntent.cancel()
        removeAlarmRecord(context, id)
        stopActiveAlarm(context, id)
    }

    fun fireNotificationNow(context: Context, id: Int, title: String, body: String) {
        ensureChannel(context)
        val appContext = context.applicationContext
        val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val openIntent = PendingIntent.getActivity(
            appContext,
            id + 10000,
            Intent(appContext, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val stopIntent = PendingIntent.getBroadcast(
            appContext,
            id + 20000,
            Intent(appContext, AlarmStopReceiver::class.java).apply {
                action = ACTION_STOP_ALARM
                putExtra(EXTRA_ID, id)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(appContext, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(appContext)
        }

        builder
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setSubText("Momucoo Alarm")
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setOngoing(false)
            .setContentIntent(openIntent)
            .setDeleteIntent(stopIntent)
            .setFullScreenIntent(openIntent, true)

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_MAX)
        }

        try {
            val largeIcon = BitmapFactory.decodeResource(
                appContext.resources,
                appContext.applicationInfo.icon
            )
            if (largeIcon != null) {
                builder.setLargeIcon(largeIcon)
            }
        } catch (_: Exception) {}

        val stopAction = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Notification.Action.Builder(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Stop Alarm",
                stopIntent
            ).build()
        } else {
            @Suppress("DEPRECATION")
            Notification.Action.Builder(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Stop Alarm",
                stopIntent
            ).build()
        }
        builder.addAction(stopAction)

        nm.notify(id, builder.build())

        // Start audible alarm chime + vibration + spoken voice reminder
        startAlarmSoundAndVoice(appContext, id, body)
    }

    private fun startAlarmSoundAndVoice(context: Context, id: Int, spokenMessage: String) {
        stopActiveAlarm(context, null)

        mainHandler.post {
            // 1. Play alarm ringtone loudly on USAGE_ALARM audio stream
            try {
                val uri = getAlarmUri()
                val ringtone = RingtoneManager.getRingtone(context, uri)
                if (ringtone != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                        ringtone.audioAttributes = AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        ringtone.isLooping = true
                    }
                    ringtone.play()
                    activeRingtone = ringtone
                }
            } catch (_: Exception) {}

            // 2. Vibrate in alarm rhythm
            try {
                val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                    vm.defaultVibrator
                } else {
                    @Suppress("DEPRECATION")
                    context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                }
                val pattern = longArrayOf(0, 500, 300, 500, 300, 500, 600)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(pattern, 0)
                }
                activeVibrator = vibrator
            } catch (_: Exception) {}

            // 3. Speak the reminder out loud after 2 seconds (e.g. "Momucoo reminder. You should take iron tablet")
            mainHandler.postDelayed({
                try {
                    val ring = activeRingtone
                    if (ring == null && activeVibrator == null) return@postDelayed
                    // Lower/pause ringtone briefly while speaking so voice is crystal clear
                    try { ring?.stop() } catch (_: Exception) {}
                    activeTts = TextToSpeech(context) { status ->
                        if (status == TextToSpeech.SUCCESS) {
                            try {
                                activeTts?.language = Locale.getDefault()
                                activeTts?.setAudioAttributes(
                                    AudioAttributes.Builder()
                                        .setUsage(AudioAttributes.USAGE_ALARM)
                                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                                        .build()
                                )
                                activeTts?.speak(
                                    "Momucoo reminder. $spokenMessage",
                                    TextToSpeech.QUEUE_FLUSH,
                                    null,
                                    "momucoo_alarm_$id"
                                )
                            } catch (_: Exception) {}
                        }
                    }
                } catch (_: Exception) {}
            }, 2200L)

            // 4. Auto-stop alarm sound & vibration after 25 seconds so it never runs forever
            val stopper = Runnable { stopActiveAlarm(context, null) }
            autoStopRunnable = stopper
            mainHandler.postDelayed(stopper, 25000L)
        }
    }

    fun stopActiveAlarm(context: Context, cancelNotificationId: Int?) {
        mainHandler.post {
            autoStopRunnable?.let { mainHandler.removeCallbacks(it) }
            autoStopRunnable = null

            try { activeRingtone?.stop() } catch (_: Exception) {}
            activeRingtone = null

            try { activeVibrator?.cancel() } catch (_: Exception) {}
            activeVibrator = null

            try {
                activeTts?.stop()
                activeTts?.shutdown()
            } catch (_: Exception) {}
            activeTts = null

            if (cancelNotificationId != null) {
                try {
                    val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    nm.cancel(cancelNotificationId)
                } catch (_: Exception) {}
            }
        }
    }

    private fun saveAlarmRecord(
        context: Context,
        id: Int,
        title: String,
        body: String,
        hour: Int,
        minute: Int,
        triggerAtMillis: Long
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val json = JSONObject().apply {
            put("id", id)
            put("title", title)
            put("body", body)
            put("hour", hour)
            put("minute", minute)
            put("triggerAtMillis", triggerAtMillis)
        }
        prefs.edit().putString("alarm_$id", json.toString()).apply()
    }

    private fun removeAlarmRecord(context: Context, id: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().remove("alarm_$id").apply()
    }

    fun rescheduleAllFromPrefs(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.all.forEach { (key, value) ->
            if (key.startsWith("alarm_") && value is String) {
                try {
                    val obj = JSONObject(value)
                    val id = obj.getInt("id")
                    val title = obj.getString("title")
                    val body = obj.getString("body")
                    val hour = obj.getInt("hour")
                    val minute = obj.getInt("minute")
                    val nextMillis = computeNextTriggerMillis(hour, minute)
                    scheduleAlarm(context, id, title, body, hour, minute, nextMillis, repeatDaily = true, persist = true)
                } catch (_: Exception) {}
            }
        }
    }
}
