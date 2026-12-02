package com.dash1971.maia_chess

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.util.zip.ZipInputStream

fun recoveryArchiveTests() {
    val root = Files.createTempDirectory("maia-recovery-export-").toFile()
    try {
        val batch = root.resolve("recovery/original").apply { mkdirs() }
        val originals = mapOf("active.json" to byteArrayOf(0, -1, 42),
            "active.json.previous" to "{ original }".toByteArray(),
            "active.json.pending" to byteArrayOf(-30, -126),
            "manifest.json" to "{ hashes }".toByteArray())
        originals.forEach { (name, bytes) -> batch.resolve(name).writeBytes(bytes) }
        batch.resolve(".copy-active.json").writeText("unverified partial copy")
        val partial = root.resolve("recovery/partial").apply { mkdirs() }
        partial.resolve("active.json").writeText("incomplete batch")
        val before = originals.mapValues { batch.resolve(it.key).readBytes().toList() }
        repeat(2) {
            val output = ByteArrayOutputStream()
            RecoveryArchive.write(root.resolve("recovery"), output)
            val actual = mutableMapOf<String, List<Byte>>()
            ZipInputStream(ByteArrayInputStream(output.toByteArray())).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    actual[entry.name] = zip.readBytes().toList()
                }
            }
            check(actual == before.mapKeys { "original/${it.key}" })
            check(originals.mapValues { batch.resolve(it.key).readBytes().toList() } == before)
        }
        check(runCatching { RecoveryArchive.write(root.resolve("missing"), ByteArrayOutputStream()) }.isFailure)
        check(runCatching { RecoveryArchive.write(partial, ByteArrayOutputStream()) }.isFailure)
        val outside = root.resolve("unrelated.json").apply { writeText("never export") }
        batch.resolve("activeSessionV1.json").delete()
        Files.createSymbolicLink(batch.resolve("activeSessionV1.json").toPath(), outside.toPath())
        check(runCatching { RecoveryArchive.write(root.resolve("recovery"), ByteArrayOutputStream()) }.isFailure)
    } finally {
        root.deleteRecursively()
    }
    println("Recovery archive checks passed: exact opaque bytes, repeat export, no source deletion, missing source and outside link rejection.")
}
