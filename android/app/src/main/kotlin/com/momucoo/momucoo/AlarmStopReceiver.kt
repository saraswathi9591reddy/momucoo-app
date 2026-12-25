package com.momucoo.momucoo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AlarmStopReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(ReminderAlarmHelper.EXTRA_ID, -1)
        ReminderAlarmHelper.stopActiveAlarm(context, if (id >= 0) id else null)
    }
}
