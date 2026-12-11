package com.touchkey.app.touchkey.receivers

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import com.touchkey.app.touchkey.TouchKeyStorage
import com.touchkey.app.touchkey.services.FloatingOverlayService

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        val settings = TouchKeyStorage.loadSettings(context)
        if (!settings.autoStartOnBoot) return
        if (!Settings.canDrawOverlays(context)) return

        val serviceIntent = Intent(context, FloatingOverlayService::class.java).apply {
            action = FloatingOverlayService.ACTION_START
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(serviceIntent)
        } else {
            context.startService(serviceIntent)
        }
    }
}
