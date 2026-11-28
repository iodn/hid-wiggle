package org.kaijinlab.hid_wiggle

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Foreground service to keep the USB gadget active while the app is backgrounded.
 *
 * This service intentionally avoids referencing app resources (R.string / R.drawable)
 * to prevent build breaks when resource merging changes. UI strings remain in Flutter.
 */
class GadgetForegroundService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var title = DEFAULT_TITLE

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        startForeground(NOTIF_ID, buildNotification(DEFAULT_TITLE))
        wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "HIDWiggle:mouse-output").apply {
                setReferenceCounted(false)
            }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        title = intent?.getStringExtra(EXTRA_TITLE) ?: title
        if (intent?.hasExtra(EXTRA_AWAKE) == true) {
            if (intent.getBooleanExtra(EXTRA_AWAKE, false)) {
                // Renewed by the live loop; expires if Dart or its channel stops.
                wakeLock?.acquire(90_000L)
            } else if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (intent?.hasExtra(EXTRA_AWAKE) != true) {
            manager.notify(NOTIF_ID, buildNotification(title))
        }
        return START_STICKY
    }

    override fun onDestroy() {
        if (wakeLock?.isHeld == true) wakeLock?.release()
        wakeLock = null
        super.onDestroy()
    }

    private fun buildNotification(title: String): Notification {
        val channelId = ensureChannel()

        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = if (launchIntent != null) {
            PendingIntent.getActivity(
                this,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
            )
        } else {
            null
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        builder
            // Always use a framework icon to avoid missing-resource issues.
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText("USB gadget is active. Tap to open HIDWiggle.")
            .setOngoing(true)
            .setOnlyAlertOnce(true)

        if (pendingIntent != null) {
            builder.setContentIntent(pendingIntent)
        }

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN) {
            builder.build()
        } else {
            @Suppress("DEPRECATION")
            builder.notification
        }
    }

    private fun ensureChannel(): String {
        val channelId = CHANNEL_ID
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = manager.getNotificationChannel(channelId)
            if (existing == null) {
                val channel = NotificationChannel(
                    channelId,
                    "HIDWiggle",
                    NotificationManager.IMPORTANCE_LOW
                )
                channel.description = "Keeps the USB gadget active while running in the background."
                manager.createNotificationChannel(channel)
            }
        }
        return channelId
    }

    companion object {
        const val NOTIF_ID = 1001
        const val EXTRA_TITLE = "title"
        const val EXTRA_AWAKE = "awake"

        private const val CHANNEL_ID = "gadgetfs_active"
        private const val DEFAULT_TITLE = "USB gadget active"
    }
}
