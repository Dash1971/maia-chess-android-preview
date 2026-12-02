package com.dash1971.maia_chess

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.util.zip.ZipInputStream

fun recoveryArchiveTests() {
    val root = Files.createTempDirectory("maia-recovery-export-").toFile()
    try {
        val batch = root.resolve("sessions/recovery/original").apply { mkdirs() }
        val originals = mapOf("active.json" to byteArrayOf(0, -1, 42),
            "active.json.previous" to "{ original }".toByteArray(),
            "active.json.pending" to byteArrayOf(-30, -126),
            "manifest.json" to "{ hashes }".toByteArray())
        originals.forEach { (name, bytes) -> batch.resolve(name).writeBytes(bytes) }
        batch.resolve(".copy-active.json").writeText("unverified partial copy")
        val partial = root.resolve("sessions/recovery/partial").apply { mkdirs() }
        partial.resolve("active.json").writeText("incomplete batch")
        val before = originals.mapValues { batch.resolve(it.key).readBytes().toList() }
        fun exported(directory: java.io.File): Map<String, List<Byte>> {
            val output = ByteArrayOutputStream()
            RecoveryArchive.write(directory, output)
            val actual = mutableMapOf<String, List<Byte>>()
            ZipInputStream(ByteArrayInputStream(output.toByteArray())).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    check(!actual.containsKey(entry.name))
                    actual[entry.name] = zip.readBytes().toList()
                }
            }
            return actual
        }
        val normalExpected = before.mapKeys { "sessions/recovery/original/${it.key}" }
        repeat(2) {
            check(exported(root) == normalExpected)
            check(originals.mapValues { batch.resolve(it.key).readBytes().toList() } == before)
        }
        val drill = root.resolve("endgame-drills/recovery/original").apply { mkdirs() }
        val drillOriginals = originals.mapValues { byteArrayOf(43) + it.value }
        drillOriginals.forEach { (name, bytes) -> drill.resolve(name).writeBytes(bytes) }
        val drillExpected = drillOriginals.mapKeys { "endgame-drills/recovery/original/${it.key}" }
            .mapValues { it.value.toList() }
        val ignored = root.resolve("unrelated/recovery/original").apply { mkdirs() }
        originals.forEach { (name, bytes) -> ignored.resolve(name).writeBytes(bytes) }
        repeat(2) {
            check(exported(root) == normalExpected + drillExpected)
            check(originals.mapValues { batch.resolve(it.key).readBytes().toList() } == before)
            check(drillOriginals.all { (name, bytes) -> drill.resolve(name).readBytes().contentEquals(bytes) })
        }
        val drillOnly = root.resolve("drill-only-root")
        val onlyBatch = drillOnly.resolve("endgame-drills/recovery/original").apply { mkdirs() }
        drillOriginals.forEach { (name, bytes) -> onlyBatch.resolve(name).writeBytes(bytes) }
        repeat(2) { check(exported(drillOnly) == drillExpected) }
        check(runCatching { RecoveryArchive.write(root.resolve("missing"), ByteArrayOutputStream()) }.isFailure)
        check(runCatching { RecoveryArchive.write(partial, ByteArrayOutputStream()) }.isFailure)
        val outside = root.resolve("unrelated.json").apply { writeText("never export") }
        val link = batch.resolve("activeSessionV1.json")
        Files.createSymbolicLink(link.toPath(), outside.toPath())
        check(runCatching { RecoveryArchive.write(root, ByteArrayOutputStream()) }.isFailure)
        link.delete()
        Files.createSymbolicLink(link.toPath(), drill.resolve("active.json").toPath())
        check(runCatching { RecoveryArchive.write(root, ByteArrayOutputStream()) }.isFailure)
    } finally {
        root.deleteRecursively()
    }
    println("Recovery archive checks passed: two fixed roots, namespaced equal batches, drill-only/repeat export, exact bytes, partial batches and per-root link rejection.")
}
