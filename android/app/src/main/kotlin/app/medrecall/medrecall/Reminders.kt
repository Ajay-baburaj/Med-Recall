package app.medrecall.medrecall

import android.Manifest
import android.app.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import java.util.Calendar

class Reminders : BroadcastReceiver() {
    companion object {
        const val ACTION = "app.medrecall.STUDY_REMINDER"
        private const val CHANNEL = "daily-study"
        fun time(context: Context) = context.getSharedPreferences("reminders", Context.MODE_PRIVATE).getInt("minutes", -1)
        fun set(context: Context, minutes: Int) {
            require(minutes == -1 || minutes in 0..1439)
            check(context.getSharedPreferences("reminders", Context.MODE_PRIVATE).edit().putInt("minutes", minutes).commit())
            schedule(context)
        }
        fun restoreOnLaunch(context: Context) {
            if (time(context) >= 0) schedule(context, restoring = true)
        }
        fun schedule(context: Context, restoring: Boolean = false) {
            val alarm = context.getSystemService(AlarmManager::class.java)
            val intent = Intent(context, Reminders::class.java).setAction(ACTION)
            val pending = PendingIntent.getBroadcast(context, 17, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            alarm.cancel(pending)
            val minutes = time(context)
            val prefs = context.getSharedPreferences("reminders", Context.MODE_PRIVATE)
            if (minutes < 0) {
                prefs.edit().remove("scheduledFor").apply()
                return
            }
            val next = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, minutes / 60)
                set(Calendar.MINUTE, minutes % 60)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                // An inexact alarm for today may still be waiting for Android to deliver it.
                val awaitingDelivery = restoring && prefs.getLong("scheduledFor", 0L) == timeInMillis
                if (timeInMillis <= System.currentTimeMillis() && !awaitingDelivery) add(Calendar.DAY_OF_YEAR, 1)
            }
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pending)
            prefs.edit().putLong("scheduledFor", next.timeInMillis).apply()
        }
    }
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION && time(context) >= 0) {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel(CHANNEL, "Daily study", NotificationManager.IMPORTANCE_DEFAULT))
            if (Build.VERSION.SDK_INT < 33 || context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                @Suppress("DEPRECATION")
                val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
                manager.notify(17, builder.setSmallIcon(R.drawable.ic_reminder).setContentTitle("MedRecall").setContentText("Your daily review is ready.").setContentIntent(open).setAutoCancel(true).build())
            }
        }
        schedule(context)
    }
}
