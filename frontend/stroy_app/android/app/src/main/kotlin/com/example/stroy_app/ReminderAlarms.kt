package com.example.stroy_app

import android.app.Activity
import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

object ReminderAlarms {
    const val ANSWER = "com.example.stroy_app.REMINDER_ANSWER"
    private const val ALARM = "com.example.stroy_app.REMINDER_ALARM"
    private const val CHANNEL = "stroy_reminder_calls_v1"
    private fun storage(context: Context) = context.getSharedPreferences("stroy_reminders", Context.MODE_PRIVATE)
    fun has(context: Context, id: Int) = storage(context).contains(id.toString())
    private fun alarmIntent(context: Context, id: Int) = PendingIntent.getBroadcast(context, id,
        Intent(context, ReminderAlarmReceiver::class.java).setAction(ALARM).putExtra("reminderId", id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun schedule(context: Context, id: Int, at: Long) {
        require(id > 0 && at > System.currentTimeMillis())
        val alarms = context.getSystemService(AlarmManager::class.java)
        alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarmIntent(context,id))
        storage(context).edit().putLong(id.toString(), at).apply()
    }

    fun restore(context: Context) {
        for ((key, at) in storage(context).all) {
            val id = key.toIntOrNull() ?: continue
            if (at is Long && at > System.currentTimeMillis()) {
                try { schedule(context,id,at) } catch (_: SecurityException) { }
            } else storage(context).edit().remove(key).apply()
        }
    }

    fun cancelAll(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val notifications = context.getSystemService(NotificationManager::class.java)
        for (key in storage(context).all.keys) {
            val id = key.toIntOrNull() ?: continue
            alarms.cancel(alarmIntent(context,id))
            notifications.cancel(CHANNEL,id)
        }
        storage(context).edit().clear().apply()
    }

    fun dismiss(context: Context, id: Int) {
        context.getSystemService(NotificationManager::class.java).cancel(CHANNEL,id)
        storage(context).edit().remove(id.toString()).apply()
    }

    fun receive(context: Context, intent: Intent) {
        if (intent.action != ALARM) { restore(context); return }
        val id = intent.getIntExtra("reminderId",0)
        if (id <= 0 || !storage(context).contains(id.toString())) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        val ringtone = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL,"Еске салу қоңыраулары",NotificationManager.IMPORTANCE_HIGH)
            channel.setSound(ringtone, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE).build())
            channel.enableVibration(true)
            manager.createNotificationChannel(channel)
        }
        val open = PendingIntent.getActivity(context,id,
            Intent(context,ReminderRingingActivity::class.java).putExtra("reminderId",id),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context,CHANNEL) else Notification.Builder(context).setSound(ringtone)
        builder.setSmallIcon(android.R.drawable.ic_menu_call)
            .setContentTitle("Stroy APP қоңырауы").setContentText("Жоспарланған еске салу")
            .setCategory(Notification.CATEGORY_CALL).setPriority(Notification.PRIORITY_MAX)
            .setVisibility(Notification.VISIBILITY_PUBLIC).setContentIntent(open).setFullScreenIntent(open,true)
            .setAutoCancel(true)
        if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(60000)
        manager.notify(CHANNEL,id,builder.build())
    }
}

class ReminderAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = ReminderAlarms.receive(context,intent)
}

class ReminderRingingActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val id = intent.getIntExtra("reminderId",0)
        if (id <= 0) { finish(); return }
        if (Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(true); setTurnScreenOn(true) }
        else window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(32,32,32,32)
        }
        layout.addView(TextView(this).apply { text="Stroy APP"; textSize=34f; gravity=Gravity.CENTER })
        layout.addView(TextView(this).apply { text="Жоспарланған еске салу"; textSize=18f; gravity=Gravity.CENTER; setPadding(0,10,0,32) })
        layout.addView(Button(this).apply {
            text="Жауап беру"
            setOnClickListener {
                val lock = getSystemService(KeyguardManager::class.java)
                if (lock.isKeyguardLocked && Build.VERSION.SDK_INT >= 26) {
                    lock.requestDismissKeyguard(this@ReminderRingingActivity, object : KeyguardManager.KeyguardDismissCallback() {
                        override fun onDismissSucceeded() { answer(id) }
                    })
                } else answer(id)
            }
        })
        layout.addView(Button(this).apply { text="Жабу"; setOnClickListener { ReminderAlarms.dismiss(this@ReminderRingingActivity,id); finish() } })
        setContentView(layout)
    }

    private fun answer(id: Int) {
        ReminderAlarms.dismiss(this,id)
        startActivity(Intent(this,MainActivity::class.java).setAction(ReminderAlarms.ANSWER).putExtra("reminderId",id)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }
}
