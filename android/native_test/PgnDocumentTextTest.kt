package com.dash1971.maia_chess

fun pgnDocumentTextTests() {
    val source = "[Event \"café\"]\n\n1. e4 *"
    for ((charset, bom) in listOf(
        Charsets.UTF_8 to byteArrayOf(0xef.toByte(), 0xbb.toByte(), 0xbf.toByte()),
        Charsets.UTF_16LE to byteArrayOf(0xff.toByte(), 0xfe.toByte()),
        Charsets.UTF_16BE to byteArrayOf(0xfe.toByte(), 0xff.toByte())
    )) check(PgnDocumentText.decode(bom + source.toByteArray(charset)) == source)
    check(PgnDocumentText.decode(source.toByteArray(Charsets.UTF_8)) == source)
    for (invalid in listOf(
        byteArrayOf(0x89.toByte(), 0x50, 0x4e, 0x47),
        byteArrayOf(0xff.toByte(), 0xfe.toByte(), 0x65),
        byteArrayOf(0x65, 0, 0x34)
    )) check(runCatching { PgnDocumentText.decode(invalid) }.isFailure)
    println("PGN document decoding checks passed: UTF-8/UTF-16 BOMs, prose, malformed and binary input.")
}
