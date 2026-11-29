// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.telemetry

/**
 * Önceki çöküşün ayrıntısı (yalnız sorun bildirimi için; ölçüme gitmez). Android 12+ yerel çöküşte işletim sisteminin
 * çıkış kaydı bir "tombstone" protobuf'u verir; burada yalnız iptal mesajı, sinyal ve çöken iş parçacığının ilk
 * çerçeveleri okunur (system/core/debuggerd/proto/tombstone.proto alan numaralarıyla). Java çöküşünde yakalayıcı
 * istisnanın sınıfını ve yığının ilk satırlarını yazar (mesaj yazılmaz).
 */
object CrashDetails {
    const val MAX_FRAMES = 12
    const val MAX_ABORT = 300

    data class Frame(val file: String, val function: String, val offset: Long, val relPc: Long) {
        fun line(): String {
            val lib = file.substringAfterLast('/').ifEmpty { "?" }
            val fn = if (function.isNotEmpty()) " $function+$offset" else ""
            return "$lib pc ${"%x".format(relPc)}$fn"
        }
    }

    data class Native(val signal: String?, val abort: String?, val thread: String?, val frames: List<Frame>) {
        fun lines(): List<String> = buildList {
            add(listOfNotNull(signal, thread?.let { "iş parçacığı $it" }).joinToString(", ").ifEmpty { "yerel çöküş" })
            abort?.let { add("iptal mesajı: $it") }
            frames.forEachIndexed { i, f -> add("#%02d %s".format(i, f.line())) }
        }
    }

    /** Tombstone protobuf'u; okunamazsa null. */
    fun parseTombstone(bytes: ByteArray): Native? = runCatching {
        val top = Proto(bytes).fields()
        val tid = top.firstOrNull { it.number == 6 }?.varint
        val abort = top.firstOrNull { it.number == 14 }?.text()?.trim()?.takeIf { it.isNotEmpty() }?.take(MAX_ABORT)
        val signal = top.firstOrNull { it.number == 10 }?.bytes?.let { Proto(it).fields() }?.let { s ->
            s.firstOrNull { it.number == 2 }?.text()?.takeIf { it.isNotEmpty() } ?: s.firstOrNull { it.number == 1 }?.varint?.let { "sinyal $it" }
        }
        // threads: map<uint32, Thread> → giriş (1: anahtar, 2: Thread).
        val threads = top.filter { it.number == 16 }.mapNotNull { e ->
            val entry = Proto(e.bytes ?: return@mapNotNull null).fields()
            val key = entry.firstOrNull { it.number == 1 }?.varint
            val value = entry.firstOrNull { it.number == 2 }?.bytes ?: return@mapNotNull null
            key to Proto(value).fields()
        }
        val crashing = threads.firstOrNull { it.first == tid }?.second ?: threads.firstOrNull()?.second
        val name = crashing?.firstOrNull { it.number == 2 }?.text()?.takeIf { it.isNotEmpty() }
        val frames = crashing.orEmpty().filter { it.number == 4 }.mapNotNull { it.bytes }.take(MAX_FRAMES).map { fb ->
            val f = Proto(fb).fields()
            Frame(
                file = f.firstOrNull { it.number == 6 }?.text().orEmpty(),
                function = f.firstOrNull { it.number == 4 }?.text().orEmpty(),
                offset = f.firstOrNull { it.number == 5 }?.varint ?: 0,
                relPc = f.firstOrNull { it.number == 1 }?.varint ?: 0,
            )
        }
        if (abort == null && frames.isEmpty() && signal == null) null else Native(signal, abort, name, frames)
    }.getOrNull()

    /** Java istisnası: sınıf, sonra yığının ilk satırları; "Caused by" zincirinden de sınıf ve ilk satır. Mesaj yok. */
    fun javaLines(error: Throwable, maxFrames: Int = MAX_FRAMES): List<String> = buildList {
        var e: Throwable? = error
        var depth = 0
        val seen = HashSet<Throwable>()
        while (e != null && depth < 4 && seen.add(e)) {
            add((if (depth == 0) "" else "neden: ") + e.javaClass.name)
            e.stackTrace.take(if (depth == 0) maxFrames else 3).forEach { add("  at $it") }
            e = e.cause
            depth++
        }
    }

    /** Çok basit protobuf okuyucu (yalnız varint ve uzunluklu alanlar; diğerleri atlanır). */
    private class Proto(private val b: ByteArray) {
        class Field(val number: Int, val varint: Long?, val bytes: ByteArray?) {
            fun text(): String? = bytes?.toString(Charsets.UTF_8)
        }

        private var i = 0

        fun fields(): List<Field> {
            val out = ArrayList<Field>()
            while (i < b.size) {
                val key = varint()
                val number = (key ushr 3).toInt()
                when ((key and 7).toInt()) {
                    0 -> out += Field(number, varint(), null)
                    1 -> skip(8)
                    2 -> {
                        val len = varint().toInt()
                        require(len >= 0 && i + len <= b.size)
                        out += Field(number, null, b.copyOfRange(i, i + len)); i += len
                    }
                    5 -> skip(4)
                    else -> error("protobuf tür ${key and 7}")
                }
            }
            return out
        }

        private fun skip(n: Int) { require(i + n <= b.size); i += n }

        private fun varint(): Long {
            var shift = 0
            var r = 0L
            while (true) {
                require(i < b.size && shift < 64)
                val v = b[i++].toInt() and 0xFF
                r = r or ((v and 0x7F).toLong() shl shift)
                if (v < 0x80) return r
                shift += 7
            }
        }
    }
}
