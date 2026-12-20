package com.poolpay.ppc_wallet

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

// Exists only in the "full" build flavor (wallet + mobile mining), never in "play" (Google Play
// bans on-device cryptocurrency mining -- that variant has no mining binary, UI, or this service
// at all). Its only job is to hold a foreground-service notification and a partial wake lock for
// as long as the user has mining turned on, so Android doesn't freeze/kill the app's process (and
// the NativeMiner subprocess running inside it) when the screen turns off or the app is
// backgrounded. The actual mining subprocess is started/stopped from Dart via NativeMiner --
// this service does not touch it directly, it just keeps the whole app process alive and awake.
class MiningForegroundService : Service() {
    companion object {
        private const val CHANNEL_ID = "ppc_mining"
        private const val NOTIFICATION_ID = 7421
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        val powerManager = getSystemService(POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "ppc_wallet:mining"
        ).apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, buildNotification())
        return START_STICKY
    }

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    private fun buildNotification(): Notification {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val existing = manager.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL_ID, "Mining", NotificationManager.IMPORTANCE_LOW)
                )
            }
        }
        val openApp = packageManager.getLaunchIntentForPackage(packageName)
        val contentIntent = if (openApp != null) {
            PendingIntent.getActivity(
                this, 0, openApp,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        } else null

        return Notification.Builder(this, CHANNEL_ID)
            .setContentTitle("PoolPayCoin mining is running")
            .setContentText("Tap to open the app. Stop mining from inside the app.")
            .setSmallIcon(applicationInfo.icon)
            .setOngoing(true)
            .setContentIntent(contentIntent)
            .build()
    }
}
