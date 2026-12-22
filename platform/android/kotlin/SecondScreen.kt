package io.github.gethorizontal63.console_cabinet

import android.app.ActivityOptions
import android.content.Context
import android.content.Intent
import android.hardware.display.DisplayManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.WindowManager
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Console Cabinet's companion screen on a two-screen device (AYN Thor,
 * Retroid Pocket DS and the like): a second Flutter view, running
 * lib/main.dart's companionMain, shown on the second built-in display.
 *
 * It never takes the keyboard or controller focus, so buttons keep going to
 * the main screen (or the game) while the companion shows the game being
 * browsed or played. Touch still works on it.
 */
class CompanionActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = SecondScreen.engine(context.applicationContext)

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
        )
        SecondScreen.activity = this
    }

    override fun onDestroy() {
        if (SecondScreen.activity === this) SecondScreen.activity = null
        super.onDestroy()
    }
}

object SecondScreen {
    private const val ENGINE_ID = "console_cabinet_companion"
    private const val CHANNEL = "console_cabinet/companion"
    private const val TYPE_INTERNAL = 1 // android.view.Display.TYPE_INTERNAL (hidden API)

    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var state: Map<*, *>? = null
    var activity: CompanionActivity? = null
    private var listening = false

    /** The companion's own engine, started once and kept for the process. */
    fun engine(app: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { return it }
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)
        val engine = FlutterEngine(app)
        val ch = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> result.success(state)
                else -> result.notImplemented()
            }
        }
        channel = ch
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "companionMain"),
        )
        cache.put(ENGINE_ID, engine)
        return engine
    }

    private fun displayIdOf(a: android.app.Activity): Int =
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            a.display?.displayId ?: -1
        } else {
            @Suppress("DEPRECATION")
            a.windowManager.defaultDisplay.displayId
        }

    private fun typeOf(d: Display): Int? = try {
        Display::class.java.getMethod("getType").invoke(d) as? Int
    } catch (_: Exception) {
        null
    }

    /** Every display, for Dart (Profile shows what was found). */
    fun describe(ctx: Context): List<Map<String, Any?>> {
        val dm = ctx.getSystemService(DisplayManager::class.java)
        val second = secondary(ctx)?.displayId
        return dm.displays.sortedBy { if (it.displayId == Display.DEFAULT_DISPLAY) 0 else 1 }.map { d ->
            val mode = d.mode
            val type = typeOf(d)
            mapOf(
                "id" to d.displayId,
                "name" to d.name,
                "width" to mode.physicalWidth,
                "height" to mode.physicalHeight,
                "builtIn" to (type == TYPE_INTERNAL),
                "default" to (d.displayId == Display.DEFAULT_DISPLAY),
                "secondary" to (d.displayId == second),
            )
        }
    }

    /**
     * The second screen of a two-screen device: a built-in display other than
     * the main one. Monitors, TVs and casting are left alone. When Android
     * won't say which displays are built in, any public second display counts.
     */
    fun secondary(ctx: Context): Display? {
        val dm = ctx.getSystemService(DisplayManager::class.java)
        val others = dm.displays.filter {
            it.displayId != Display.DEFAULT_DISPLAY &&
                (it.flags and Display.FLAG_PRIVATE) == 0 &&
                it.state != Display.STATE_OFF
        }
        if (others.isEmpty()) return null
        val types = others.map { typeOf(it) }
        if (types.all { it == null }) return others.first()
        return others.zip(types).firstOrNull { it.second == TYPE_INTERNAL }?.first
    }

    /** Tells Dart when displays come and go (a lid closed, a screen switched off). */
    fun listen(ctx: Context, onChange: () -> Unit) {
        if (listening) return
        listening = true
        ctx.getSystemService(DisplayManager::class.java).registerDisplayListener(
            object : DisplayManager.DisplayListener {
                override fun onDisplayAdded(displayId: Int) = onChange()
                override fun onDisplayRemoved(displayId: Int) {
                    activity?.let { if (displayIdOf(it) == displayId) it.finish() }
                    onChange()
                }
                override fun onDisplayChanged(displayId: Int) = Unit
            },
            main,
        )
    }

    /** Shows [newState] on the companion, opening it on the second screen if needed. */
    fun show(app: Context, newState: Map<*, *>): Boolean {
        state = newState
        val d = secondary(app) ?: return false
        engine(app)
        channel?.invokeMethod("state", newState)
        val open = activity
        if (open != null && !open.isFinishing && displayIdOf(open) == d.displayId) return true
        open?.finish()
        val i = Intent(app, CompanionActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK)
        return try {
            app.startActivity(i, ActivityOptions.makeBasic().setLaunchDisplayId(d.displayId).toBundle())
            true
        } catch (_: Exception) {
            // Display not open to apps, or the system refused: no companion.
            false
        }
    }

    /** Updates what the companion shows without opening it. */
    fun update(newState: Map<*, *>) {
        state = newState
        channel?.invokeMethod("state", newState)
    }

    /** Closes the companion so an emulator can use the second screen. True if it was open. */
    fun hide(): Boolean {
        val open = activity ?: return false
        open.finish()
        activity = null
        return true
    }
}
