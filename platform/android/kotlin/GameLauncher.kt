package io.github.gethorizontal63.console_cabinet

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File

/** Shares game files with emulators as content:// links (authority "<package>.games"). */
class GameFileProvider : FileProvider()

/**
 * Starts a game in an Android emulator the way ES-DE does: an explicit
 * activity with the emulator's own action, data and extras (see the catalog's
 * "launch" section). Placeholders: {rom} file path, {rom_uri} content link,
 * {core} RetroArch core name, {pkg} the package that is being started.
 */
object GameLauncher {
    private const val GRANT = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    /** Returns the package that was started; throws if no listed activity is installed. */
    fun launch(ctx: Context, spec: Map<*, *>, rom: String, core: String?): String {
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.games", File(rom))
        var last: Exception? = null
        for (c in (spec["components"] as? List<*>).orEmpty()) {
            val comp = ComponentName.unflattenFromString(c.toString()) ?: continue
            val pkg = comp.packageName
            fun fill(s: String) = s.replace("{rom_uri}", uri.toString()).replace("{rom}", rom)
                .replace("{core}", core ?: "").replace("{pkg}", pkg)

            val i = Intent().setComponent(comp)
            (spec["action"] as? String)?.let { i.action = it }
            (spec["category"] as? String)?.let { i.addCategory(it) }
            (spec["data"] as? String)?.let { i.data = Uri.parse(fill(it)) }
            (spec["extras"] as? Map<*, *>)?.forEach { (k, v) -> i.putExtra(k.toString(), fill(v.toString())) }
            (spec["boolExtras"] as? Map<*, *>)?.forEach { (k, v) -> i.putExtra(k.toString(), v == true) }
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or GRANT)
            if (spec["clearTask"] == true) i.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            try {
                // Links passed in extras aren't covered by the intent's grant flags.
                ctx.grantUriPermission(pkg, uri, GRANT)
            } catch (_: Exception) {
                // Package not installed; startActivity below reports it.
            }
            try {
                ctx.startActivity(i)
                return pkg
            } catch (e: ActivityNotFoundException) {
                last = e
            } catch (e: SecurityException) {
                last = e
            }
        }
        throw last ?: ActivityNotFoundException("No emulator activity listed")
    }

    /** Opens the first installed app of [packages]; false when none is installed. */
    fun openApp(ctx: Context, packages: List<*>): Boolean {
        for (p in packages) {
            val i = ctx.packageManager.getLaunchIntentForPackage(p.toString()) ?: continue
            ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return true
        }
        return false
    }
}
