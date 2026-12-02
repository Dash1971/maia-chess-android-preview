package com.dash1971.maia_chess

import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/** Explicit recovery export; no deletion or interpretation of the original bytes. */
object RecoveryArchive {
    fun write(folder: File, output: OutputStream) {
        if (!folder.isDirectory) throw IOException("No recovery files")
        ZipOutputStream(output).use { zip ->
            // Recovery batches contain direct files only. Never follow outside links.
            folder.walkTopDown().maxDepth(2).filter { it.isFile }.forEach { file ->
                if (!file.canonicalPath.startsWith(folder.canonicalPath + File.separator)) {
                    throw IOException("Invalid recovery file")
                }
                zip.putNextEntry(ZipEntry(file.relativeTo(folder).invariantSeparatorsPath))
                file.inputStream().use { it.copyTo(zip) }
                zip.closeEntry()
            }
        }
    }
}
