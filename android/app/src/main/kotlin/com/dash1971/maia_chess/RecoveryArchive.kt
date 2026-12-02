package com.dash1971.maia_chess

import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/** Explicit recovery export; no deletion or interpretation of the original bytes. */
object RecoveryArchive {
    fun write(dataDirectory: File, output: OutputStream) {
        val names = listOf("active.json", "active.json.previous", "active.json.pending", "activeSessionV1.json")
        val files = listOf("sessions", "endgame-drills").flatMap { name ->
            val folder = dataDirectory.resolve("$name/recovery")
            folder.listFiles().orEmpty().filter { it.isDirectory }.flatMap batches@ { batch ->
                if (!batch.resolve("manifest.json").isFile) return@batches emptyList()
                val originals = names.map { batch.resolve(it) }.filter { it.isFile }
                if (originals.isEmpty()) throw IOException("Incomplete recovery batch")
                (originals + batch.resolve("manifest.json")).map { folder to it }
            }
        }
        if (files.isEmpty()) throw IOException("No complete recovery files")
        ZipOutputStream(output).use { zip ->
            for ((folder, file) in files) {
                if (!file.canonicalPath.startsWith(folder.canonicalPath + File.separator)) {
                    throw IOException("Invalid recovery file")
                }
                zip.putNextEntry(ZipEntry(file.relativeTo(dataDirectory).invariantSeparatorsPath))
                file.inputStream().use { it.copyTo(zip) }
                zip.closeEntry()
            }
        }
    }
}
