package com.momucoo.momucoo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager

class ReminderAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(ReminderAlarmHelper.EXTRA_ID, 1001)
        val title = intent.getStringExtra(ReminderAlarmHelper.EXTRA_TITLE) ?: "Momucoo Reminder"
        val body = intent.getStringExtra(ReminderAlarmHelper.EXTRA_BODY) ?: "Time for your daily care task!"
        val hour = intent.getIntExtra(ReminderAlarmHelper.EXTRA_HOUR, -1)
        val minute = intent.getIntExtra(ReminderAlarmHelper.EXTRA_MINUTE, -1)
        val repeatDaily = intent.getBooleanExtra(ReminderAlarmHelper.EXTRA_REPEAT_DAILY, false)

        // Keep CPU awake briefly while alarm rings and TTS speaks
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            val wl = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "momucoo:AlarmWakeLock"
            )
            wl.acquire(35000L)
        } catch (_: Exception) {}

        ReminderAlarmHelper.fireNotificationNow(context, id, title, body)

        // Automatically schedule for tomorrow if it's a daily reminder
        if (repeatDaily && hour >= 0 && minute >= 0) {
            val nextMillis = ReminderAlarmHelper.computeNextTriggerMillis(hour, minute, forceTomorrow = true)
            ReminderAlarmHelper.scheduleAlarm(
                context = context,
                id = id,
                title = title,
                body = body,
                hour = hour,
                minute = minute,
                triggerAtMillis = nextMillis,
                repeatDaily = true,
                persist = true
            )
        }
    }
}
