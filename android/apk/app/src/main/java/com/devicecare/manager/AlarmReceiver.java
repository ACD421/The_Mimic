package com.devicecare.manager;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.SystemClock;

/**
 * The Mimic — Alarm Receiver
 * Persistence Tier 1: Periodic wakeup via exact alarms.
 * Reschedules itself after each trigger for indefinite persistence.
 */
public class AlarmReceiver extends BroadcastReceiver {

    private static final long INTERVAL = 15 * 60 * 1000; // 15 minutes

    @Override
    public void onReceive(Context context, Intent intent) {
        // Restart service
        Intent serviceIntent = new Intent(context, MimicForegroundService.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(serviceIntent);
        } else {
            context.startService(serviceIntent);
        }

        // Reschedule next alarm
        scheduleAlarm(context);
    }

    public static void scheduleAlarm(Context context) {
        AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        Intent intent = new Intent(context, AlarmReceiver.class);
        PendingIntent pi = PendingIntent.getBroadcast(context, 0, intent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            am.setExactAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    SystemClock.elapsedRealtime() + INTERVAL,
                    pi);
        } else {
            am.setExact(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    SystemClock.elapsedRealtime() + INTERVAL,
                    pi);
        }
    }
}
