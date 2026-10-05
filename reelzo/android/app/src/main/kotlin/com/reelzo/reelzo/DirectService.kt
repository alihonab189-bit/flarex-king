package com.reelzo.reelzo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder

/**
 * FLAREX DIRECT — the foreground service that keeps the chain alive.
 *
 * FLAREX KING's network is not a background job the OS may kill: the chain
 * (device-to-device links, the store-and-forward outbox, presence) lives
 * under a persistent notification — exactly how a WhatsApp call survives
 * on Xiaomi/Oppo. As long as the user sees "FLAREX DIRECT is running",
 * the system cannot silently kill the chain, and the user can always tap
 * it to jump straight back into the app.
 */
class DirectService : Service() {

    companion object {
        const val CHANNEL_ID = "flarex_direct"
        const val NOTIFICATION_ID = 47778
    }

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "FLAREX Direct",
                NotificationManager.IMPORTANCE_LOW, // silent, persistent
            )
            channel.description =
                "Keeps the FLAREX KING network (chain) connected."
            channel.setShowBadge(false)
            val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(channel)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, buildNotification())
        // START_STICKY — if the system still kills us (extreme memory
        // pressure), the service is restarted with the chain.
        return START_STICKY
    }

    private fun buildNotification(): Notification {
        val tap = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle("FLAREX DIRECT is running")
            .setContentText("FLAREX KING network active · tap to open")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(tap)
            .setOngoing(true)
            .build()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
