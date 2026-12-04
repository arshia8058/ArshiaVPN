package com.arshia.vpn

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log

/**
 * Keeps ArshiaVPN running while the in-app update downloads, with a
 * notification of its progress: the download itself is the app's (Dart,
 * app_updater.dart); this only tells Android not to stop the app when the
 * user leaves it (Home, another app). If the app is closed for good, the
 * download stops and continues from where it stopped the next time.
 *
 * Nothing runs when no download does: the app starts it when a download
 * starts and stops it when it ends, fails or is cancelled.
 */
class UpdateDownloadService : Service() {
    companion object {
        private const val TAG = "UpdateDownload"
        private const val CHANNEL = "update_download"
        private const val NOTIFICATION_ID = 0x5550

        @Volatile
        private var running = false

        /** Shows the download's progress ([on]), or ends it. */
        fun show(c: Context, on: Boolean, received: Long, total: Long) {
            val ctx = c.applicationContext
            if (!on) {
                if (running) ctx.stopService(Intent(ctx, UpdateDownloadService::class.java))
                return
            }
            if (running) {
                // Already in the foreground: only the notification changes.
                ctx.getSystemService(NotificationManager::class.java)
                    .notify(NOTIFICATION_ID, notification(ctx, received, total))
                return
            }
            val intent = Intent(ctx, UpdateDownloadService::class.java)
                .putExtra("received", received)
                .putExtra("total", total)
            try {
                ctx.startForegroundService(intent)
            } catch (e: Exception) {
                // Android refused (the app was not on screen): the download
                // goes on while the app runs, without the notification.
                Log.w(TAG, "not started: ${e.javaClass.simpleName}")
            }
        }

        private fun persian(c: Context) =
            c.resources.configuration.locales[0].language == "fa"

        private fun notification(c: Context, received: Long, total: Long): Notification {
            val manager = c.getSystemService(NotificationManager::class.java)
            val fa = persian(c)
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    if (fa) "دانلود به‌روزرسانی" else "Update download",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { setShowBadge(false) },
            )
            val open = PendingIntent.getActivity(
                c, 0,
                Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val percent = if (total > 0) ((received * 100) / total).toInt().coerceIn(0, 100) else 0
            val text = when {
                total > 0 && fa -> "$percent٪ · ${mb(received)} از ${mb(total)} MB"
                total > 0 -> "$percent% · ${mb(received)} of ${mb(total)} MB"
                else -> "${mb(received)} MB"
            }
            return Notification.Builder(c, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_logo)
                .setContentTitle(if (fa) "در حال دانلود به‌روزرسانی ArshiaVPN" else "Downloading the ArshiaVPN update")
                .setContentText(text)
                .setProgress(100, percent, total <= 0)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(open)
                .build()
        }

        private fun mb(bytes: Long) = String.format(java.util.Locale.US, "%.1f", bytes / 1048576.0)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val received = intent?.getLongExtra("received", 0) ?: 0
        val total = intent?.getLongExtra("total", 0) ?: 0
        val n = notification(this, received, total)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(NOTIFICATION_ID, n)
            }
            running = true
        } catch (e: Exception) {
            Log.w(TAG, "foreground refused: ${e.javaClass.simpleName}")
            stopSelf()
        }
        return START_NOT_STICKY
    }

    /** Android 15's limit for this kind of work: stop rather than be stopped. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelf()
    }

    override fun onDestroy() {
        running = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
}
