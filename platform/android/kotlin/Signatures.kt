package io.github.gethorizontal63.console_cabinet

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.os.Build

/**
 * Android only installs an update over an app signed with the same key.
 * Checked before handing a downloaded update to the installer, so a key
 * change is explained instead of ending in "App not installed".
 */
object Signatures {
    @Suppress("DEPRECATION")
    private val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES

    /** Current signers, plus earlier ones the key was rotated from. */
    @Suppress("DEPRECATION")
    private fun signers(p: PackageInfo): Pair<Set<Signature>, Set<Signature>> {
        if (Build.VERSION.SDK_INT >= 28) {
            val si = p.signingInfo ?: return emptySet<Signature>() to emptySet()
            return if (si.hasMultipleSigners()) {
                si.apkContentsSigners.toSet() to si.apkContentsSigners.toSet()
            } else {
                val history = si.signingCertificateHistory.orEmpty()
                setOfNotNull(history.lastOrNull()) to history.toSet()
            }
        }
        val s = p.signatures.orEmpty().toSet()
        return s to s
    }

    /** True when the APK at [path] can update this app; null when it can't be read. */
    @Suppress("DEPRECATION")
    fun apkMatches(ctx: Context, path: String): Boolean? {
        val pm = ctx.packageManager
        val archive = pm.getPackageArchiveInfo(path, flags) ?: return null
        if (archive.packageName != ctx.packageName) return false
        archive.applicationInfo?.let {
            it.sourceDir = path
            it.publicSourceDir = path
        }
        val mine = pm.getPackageInfo(ctx.packageName, flags)
        val (newCurrent, newHistory) = signers(archive)
        val (oldCurrent, _) = signers(mine)
        if (newCurrent.isEmpty() || oldCurrent.isEmpty()) return null
        // Same key, or the new key was rotated from the installed one.
        return newCurrent == oldCurrent || oldCurrent.any { it in newHistory }
    }
}
