package io.github.gethorizontal63.console_cabinet

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Foreground service that keeps the app process (and its Flutter engine, where
 * the downloads run) alive in the background, with an ongoing progress
 * notification and a "Cancel all" action.
 */
class DownloadService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var title = "Downloading"
    private var text = ""
    private var percent = -1

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        NativeBridge.ensureChannels(this)
        instance = this
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ConsoleCabinet:downloads")
            .apply { setReferenceCounted(false); acquire(6 * 60 * 60 * 1000L) }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_CANCEL) {
            NativeBridge.cancelAll()
            return START_NOT_STICKY
        }
        intent?.let {
            title = it.getStringExtra(EXTRA_TITLE) ?: title
            text = it.getStringExtra(EXTRA_TEXT) ?: text
            percent = it.getIntExtra(EXTRA_PERCENT, percent)
        }
        val n = build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIFICATION_ID, n)
        }
        return START_NOT_STICKY
    }

    fun update(title: String, text: String, percent: Int) {
        this.title = title
        this.text = text
        this.percent = percent
        getSystemService(android.app.NotificationManager::class.java).notify(NOTIFICATION_ID, build())
    }

    private fun build(): Notification {
        val cancel = PendingIntent.getService(
            this, 1, Intent(this, DownloadService::class.java).setAction(ACTION_CANCEL),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, NativeBridge.CHANNEL_PROGRESS)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, percent.coerceIn(0, 100), percent < 0)
            .setContentIntent(NativeBridge.openAppIntent(this))
            .addAction(Notification.Action.Builder(null, "Cancel all", cancel).build())
            .build()
    }

    override fun onDestroy() {
        instance = null
        wakeLock?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }

    companion object {
        private const val NOTIFICATION_ID = 4210
        private const val ACTION_CANCEL = "io.github.gethorizontal63.console_cabinet.CANCEL_ALL"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val EXTRA_PERCENT = "percent"
        private var instance: DownloadService? = null

        fun show(ctx: Context, title: String, text: String, percent: Int) {
            val running = instance
            if (running != null) {
                running.update(title, text, percent)
                return
            }
            val i = Intent(ctx, DownloadService::class.java)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_TEXT, text)
                .putExtra(EXTRA_PERCENT, percent)
            try {
                ctx.startForegroundService(i)
            } catch (_: Exception) {
                // Android 12+ refuses to start a foreground service from the background;
                // downloads still run while the app stays in memory.
            }
        }

        fun stop(ctx: Context) {
            if (instance != null) ctx.stopService(Intent(ctx, DownloadService::class.java))
        }
    }
}
