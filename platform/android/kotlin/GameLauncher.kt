package io.github.gethorizontal63.console_cabinet

import android.app.ActivityOptions
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.view.Display
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File

/** Shares game files with emulators as content:// links (authority "<package>.games"). */
class GameFileProvider : FileProvider()

/**
 * Starts a game in an Android emulator the way ES-DE does: an explicit
 * activity with the emulator's own action, data and extras (see the catalog's
 * "launch" section, taken from ES-DE's es_systems.xml and es_find_rules.xml).
 *
 * Placeholders, with their ES-DE names:
 *  {rom}          %ROM%         absolute path of the game file
 *  {rom_saf}      %ROMSAF%      storage document URI (content://com.android.externalstorage.documents/...)
 *  {rom_uri}      %ROMPROVIDER% link from this app's FileProvider, with a read grant
 *  {rom_contents} %INJECT%=%ROM% the game file's text (title ids in .psvita / .steam files)
 *  {core} RetroArch core name, {pkg} the package being started.
 *
 * Read/write grants are only added for {rom_uri}: it is the only link this
 * app can grant. Storage document links rely on the emulator having been
 * given the ROM folder, exactly as with ES-DE.
 */
object GameLauncher {
    private const val GRANT = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    private const val EXTERNAL_DOCS = "com.android.externalstorage.documents"

    /** Returns the package that was started; throws if no listed activity is installed. */
    fun launch(ctx: Context, spec: Map<*, *>, rom: String, core: String?): String {
        val file = File(rom)
        val provider by lazy { FileProvider.getUriForFile(ctx, "${ctx.packageName}.games", file) }
        val saf by lazy { safUri(file) }
        val contents by lazy { inject(file) }
        var usesProvider = false

        fun fill(s: String, pkg: String): String {
            var out = s
            if (out.contains("{rom_uri}")) {
                usesProvider = true
                out = out.replace("{rom_uri}", provider.toString())
            }
            if (out.contains("{rom_saf}")) {
                // Not on shared storage (no document link): use the shared link instead.
                val link = saf ?: provider.also { usesProvider = true }
                out = out.replace("{rom_saf}", link.toString())
            }
            if (out.contains("{rom_contents}")) out = out.replace("{rom_contents}", contents)
            return out.replace("{rom}", rom).replace("{core}", core ?: "").replace("{pkg}", pkg)
        }

        fun build(pkg: String, comp: ComponentName?): Intent {
            usesProvider = false
            val i = Intent()
            if (comp != null) i.component = comp else i.setPackage(pkg)
            (spec["action"] as? String)?.takeIf { it.isNotBlank() }?.let { i.action = it }
            if (comp == null && i.action == null) i.action = Intent.ACTION_VIEW
            (spec["category"] as? String)?.takeIf { it.isNotBlank() }?.let { i.addCategory(it) }
            (spec["data"] as? String)?.takeIf { it.isNotBlank() }?.let { i.data = Uri.parse(fill(it, pkg)) }
            (spec["extras"] as? Map<*, *>)?.forEach { (k, v) -> i.putExtra(k.toString(), fill(v.toString(), pkg)) }
            (spec["boolExtras"] as? Map<*, *>)?.forEach { (k, v) -> i.putExtra(k.toString(), v == true) }
            (spec["intExtras"] as? Map<*, *>)?.forEach { (k, v) ->
                fill(v.toString(), pkg).trim().toIntOrNull()?.let { n -> i.putExtra(k.toString(), n) }
            }
            (spec["arrayExtras"] as? Map<*, *>)?.forEach { (k, v) ->
                val arr = (v as? List<*>).orEmpty().map { fill(it.toString(), pkg) }.toTypedArray()
                i.putExtra(k.toString(), arr)
            }
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (spec["clearTask"] == true) i.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            if (usesProvider) {
                i.addFlags(GRANT)
                // Grant flags only cover data and clip data; the clip makes
                // them cover the link when it is passed as an extra too.
                i.clipData = ClipData.newRawUri("game", provider)
                try {
                    ctx.grantUriPermission(pkg, provider, GRANT)
                } catch (_: Exception) {
                    // Package not installed; startActivity below reports it.
                }
            }
            return i
        }

        // The game opens on the main screen; on a two-screen device the
        // second one stays with the companion (or the emulator's own use).
        val options = ActivityOptions.makeBasic().setLaunchDisplayId(Display.DEFAULT_DISPLAY).toBundle()
        var last: Exception? = null
        for (c in (spec["components"] as? List<*>).orEmpty()) {
            val comp = ComponentName.unflattenFromString(c.toString()) ?: continue
            try {
                ctx.startActivity(build(comp.packageName, comp), options)
                return comp.packageName
            } catch (e: ActivityNotFoundException) {
                last = e
            } catch (e: SecurityException) {
                last = e
            }
        }
        // User-added apps: no activity named, Android picks the app's own
        // activity for the action and link. Some apps only match with a type.
        for (p in (spec["packages"] as? List<*>).orEmpty()) {
            val pkg = p.toString()
            val base = build(pkg, null)
            val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase())
            val tries = listOfNotNull(
                base,
                base.data?.let { d -> mime?.let { Intent(base).setDataAndType(d, it) } },
                base.data?.let { d -> Intent(base).setDataAndType(d, "*/*") },
            )
            for (i in tries) {
                if (i.resolveActivity(ctx.packageManager) == null) continue
                try {
                    ctx.startActivity(i, options)
                    return pkg
                } catch (e: ActivityNotFoundException) {
                    last = e
                } catch (e: SecurityException) {
                    last = e
                }
            }
            if (last == null) last = ActivityNotFoundException("$pkg has no activity that opens games this way")
        }
        throw last ?: ActivityNotFoundException("No emulator activity listed")
    }

    /**
     * ES-DE's %ROMSAF%: the file as a document of Android's external storage
     * provider. Internal storage is "primary:<path>", SD cards "<UUID>:<path>".
     */
    private fun safUri(file: File): Uri? {
        val path = try {
            file.canonicalPath
        } catch (_: Exception) {
            file.absolutePath
        }
        val primary = Environment.getExternalStorageDirectory().absolutePath.trimEnd('/')
        val docId = when {
            path.startsWith("$primary/") -> "primary:" + path.removePrefix("$primary/")
            path.startsWith("/storage/") -> {
                val rest = path.removePrefix("/storage/")
                val volume = rest.substringBefore('/')
                if (volume.isEmpty() || volume == "emulated" || volume == "self") return null
                "$volume:" + rest.substringAfter('/', "")
            }
            else -> return null
        }
        return DocumentsContract.buildDocumentUri(EXTERNAL_DOCS, docId)
    }

    /** ES-DE's %INJECT%=%ROM%: the game file's text, at most 4096 bytes. */
    private fun inject(file: File): String = try {
        if (file.isFile && file.length() in 1..4096) file.readText().trim() else ""
    } catch (_: Exception) {
        ""
    }

    /** Opens the first installed app of [packages]; false when none is installed. */
    fun openApp(ctx: Context, packages: List<*>): Boolean {
        val options = ActivityOptions.makeBasic().setLaunchDisplayId(Display.DEFAULT_DISPLAY).toBundle()
        for (p in packages) {
            val pm = ctx.packageManager
            val i = pm.getLaunchIntentForPackage(p.toString())
                ?: pm.getLeanbackLaunchIntentForPackage(p.toString())
                ?: continue
            ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), options)
            return true
        }
        return false
    }

    /** Apps with a launcher icon (phone or TV), for adding one as an emulator. */
    fun installedApps(ctx: Context): List<Map<String, String>> {
        val pm = ctx.packageManager
        val seen = HashMap<String, String>()
        for (cat in listOf(Intent.CATEGORY_LAUNCHER, Intent.CATEGORY_LEANBACK_LAUNCHER)) {
            val i = Intent(Intent.ACTION_MAIN).addCategory(cat)
            val list = if (Build.VERSION.SDK_INT >= 33) {
                pm.queryIntentActivities(i, PackageManager.ResolveInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(i, 0)
            }
            for (r in list) {
                val pkg = r.activityInfo?.packageName ?: continue
                if (pkg == ctx.packageName || seen.containsKey(pkg)) continue
                seen[pkg] = r.loadLabel(pm)?.toString() ?: pkg
            }
        }
        return seen.map { (pkg, label) -> mapOf("package" to pkg, "label" to label) }
    }
}
