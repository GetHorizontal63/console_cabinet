package io.github.gethorizontal63.console_cabinet

import org.apache.commons.compress.archivers.sevenz.SevenZFile
import org.apache.commons.compress.archivers.zip.ZipFile
import java.io.File
import java.io.IOException

/**
 * Extracts .zip and .7z archives with Apache Commons Compress (as
 * romm_to_esde_downloader does). Entries that would land outside the
 * destination (zip-slip) are skipped.
 */
object Extractor {
    fun extract(archive: File, dest: File) {
        dest.mkdirs()
        val root = dest.canonicalFile
        when {
            archive.name.endsWith(".zip", ignoreCase = true) -> unzip(archive, root)
            archive.name.endsWith(".7z", ignoreCase = true) -> un7z(archive, root)
            else -> throw IOException("Unsupported archive: ${archive.name}")
        }
    }

    private fun target(root: File, name: String): File? {
        val f = File(root, name).canonicalFile
        return if (f.path == root.path || f.path.startsWith(root.path + File.separator)) f else null
    }

    private fun unzip(archive: File, root: File) {
        ZipFile.builder().setFile(archive).get().use { zip ->
            val entries = zip.entries
            while (entries.hasMoreElements()) {
                val e = entries.nextElement()
                val out = target(root, e.name) ?: continue
                if (e.isDirectory) {
                    out.mkdirs()
                    continue
                }
                out.parentFile?.mkdirs()
                zip.getInputStream(e).use { input -> out.outputStream().use { input.copyTo(it, 256 * 1024) } }
            }
        }
    }

    private fun un7z(archive: File, root: File) {
        SevenZFile.builder().setFile(archive).get().use { sz ->
            val buf = ByteArray(256 * 1024)
            while (true) {
                val e = sz.nextEntry ?: break
                val out = target(root, e.name) ?: continue
                if (e.isDirectory) {
                    out.mkdirs()
                    continue
                }
                out.parentFile?.mkdirs()
                out.outputStream().use { os ->
                    while (true) {
                        val n = sz.read(buf)
                        if (n < 0) break
                        os.write(buf, 0, n)
                    }
                }
            }
        }
    }
}
