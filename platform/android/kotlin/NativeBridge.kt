package io.github.gethorizontal63.console_cabinet

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** The "console_cabinet/native" channel used by lib/services/native_bridge.dart. */
object NativeBridge {
    private const val CHANNEL = "console_cabinet/native"
    const val CHANNEL_PROGRESS = "downloads"
    const val CHANNEL_DONE = "downloads_done"

    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newFixedThreadPool(2)
    private var channel: MethodChannel? = null

    fun attach(engine: FlutterEngine, app: Context) {
        ensureChannels(app)
        val ch = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "extract" -> {
                    val archive = call.argument<String>("archive")
                    val dest = call.argument<String>("dest")
                    if (archive == null || dest == null) {
                        result.error("args", "archive and dest are required", null)
                        return@setMethodCallHandler
                    }
                    io.execute {
                        try {
                            Extractor.extract(File(archive), File(dest))
                            main.post { result.success(null) }
                        } catch (e: Exception) {
                            main.post { result.error("extract", e.message ?: e.javaClass.simpleName, null) }
                        }
                    }
                }
                "progress" -> {
                    DownloadService.show(
                        app,
                        call.argument<String>("title") ?: "Downloading",
                        call.argument<String>("text") ?: "",
                        call.argument<Int>("percent") ?: -1,
                    )
                    result.success(null)
                }
                "stop" -> {
                    DownloadService.stop(app)
                    result.success(null)
                }
                "notify" -> {
                    notify(app, call.argument<Int>("id") ?: 1, call.argument<String>("title") ?: "", call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "launchGame" -> {
                    val spec = call.argument<Map<*, *>>("spec")
                    val rom = call.argument<String>("rom")
                    if (spec == null || rom == null) {
                        result.error("args", "spec and rom are required", null)
                        return@setMethodCallHandler
                    }
                    val start = {
                        try {
                            result.success(GameLauncher.launch(app, spec, rom, call.argument<String>("core")))
                        } catch (e: android.content.ActivityNotFoundException) {
                            result.error("notInstalled", e.message ?: "Emulator not installed", null)
                        } catch (e: Exception) {
                            result.error("launch", e.message ?: e.javaClass.simpleName, null)
                        }
                    }
                    playing(call.argument<String>("title"), call.argument<String>("console"))
                    if (call.argument<Boolean>("releaseSecondScreen") == true && SecondScreen.hide()) {
                        // Give the second screen a moment to clear before the emulator wants it.
                        main.postDelayed({ start() }, 350)
                    } else {
                        start()
                    }
                }
                "openApp" -> {
                    if (call.argument<Boolean>("releaseSecondScreen") == true) SecondScreen.hide()
                    result.success(GameLauncher.openApp(app, call.argument<List<*>>("packages").orEmpty()))
                }
                "installedApps" -> io.execute {
                    val apps = try {
                        GameLauncher.installedApps(app)
                    } catch (_: Exception) {
                        emptyList()
                    }
                    main.post { result.success(apps) }
                }
                "displays" -> {
                    SecondScreen.listen(app) { channel?.invokeMethod("displaysChanged", null) }
                    result.success(SecondScreen.describe(app))
                }
                "showCompanion" -> result.success(SecondScreen.show(app, call.argument<Map<*, *>>("state") ?: emptyMap<String, Any>()))
                "hideCompanion" -> {
                    SecondScreen.hide()
                    result.success(null)
                }
                "apkMatchesSignature" -> {
                    val path = call.argument<String>("path")
                    result.success(path?.let { Signatures.apkMatches(app, it) })
                }
                "canInstallPackages" -> result.success(app.packageManager.canRequestPackageInstalls())
                "openInstallPermission" -> {
                    val i = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${app.packageName}"))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    app.startActivity(i)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** The companion screen shows the game that was just started. */
    private fun playing(title: String?, console: String?) {
        if (title == null) return
        SecondScreen.update(mapOf("mode" to "playing", "title" to title, "console" to (console ?: "")))
    }

    /** "Cancel all" on the download notification. */
    fun cancelAll() = main.post { channel?.invokeMethod("cancelAll", null) }

    fun ensureChannels(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_PROGRESS, "Downloads in progress", NotificationManager.IMPORTANCE_LOW)
                .apply { setShowBadge(false) },
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_DONE, "Finished downloads", NotificationManager.IMPORTANCE_DEFAULT),
        )
    }

    fun openAppIntent(ctx: Context): PendingIntent {
        val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
            ?: Intent(ctx, MainActivity::class.java)
        launch.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(ctx, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun notify(ctx: Context, id: Int, title: String, text: String) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 33 && !nm.areNotificationsEnabled()) return
        val n = Notification.Builder(ctx, CHANNEL_DONE)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(openAppIntent(ctx))
            .setAutoCancel(true)
            .build()
        try {
            nm.notify(id, n)
        } catch (_: SecurityException) {
            // Notification permission not granted.
        }
    }
}
