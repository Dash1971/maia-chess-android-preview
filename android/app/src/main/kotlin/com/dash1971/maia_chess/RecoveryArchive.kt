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
        val names = listOf("active.json", "active.json.previous", "active.json.pending", "activeSessionV1.json")
        val files = folder.listFiles().orEmpty().filter { it.isDirectory }.flatMap { batch ->
            if (!batch.resolve("manifest.json").isFile) return@flatMap emptyList()
            val originals = names.map { batch.resolve(it) }.filter { it.isFile }
            if (originals.isEmpty()) throw IOException("Incomplete recovery batch")
            originals + batch.resolve("manifest.json")
        }
        if (files.isEmpty()) throw IOException("No complete recovery files")
        ZipOutputStream(output).use { zip ->
            for (file in files) {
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
