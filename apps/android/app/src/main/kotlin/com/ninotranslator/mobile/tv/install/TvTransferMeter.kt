// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.tv.install

import java.io.FilterInputStream
import java.io.InputStream

/**
 * TV'ye giden paket dosyasının bayt sayacı. Kurucular gönderdikleri akışı [wrap] ile sarar; kurulum oturumu
 * [listener]'ı kurar ve kartta yüzde + MB gösterir. Aynı anda tek kurulum olduğu için tek dinleyici yeter.
 */
object TvTransferMeter {
    @Volatile var listener: ((sent: Long, total: Long) -> Unit)? = null

    fun wrap(input: InputStream, total: Long): InputStream {
        val l = listener ?: return input
        l(0, total)
        return Counting(input, total, l)
    }

    private class Counting(input: InputStream, private val total: Long, private val l: (Long, Long) -> Unit) : FilterInputStream(input) {
        private var sent = 0L
        private var shown = -1L

        private fun add(n: Long) {
            if (n <= 0) return
            sent += n
            // En çok her 32 KB'de ve sonda bildirilir.
            if (sent - shown >= 32 * 1024 || sent >= total) { shown = sent; runCatching { l(sent.coerceAtMost(total), total) } }
        }

        override fun read(): Int = super.read().also { if (it >= 0) add(1) }
        override fun read(b: ByteArray, off: Int, len: Int): Int = super.read(b, off, len).also { add(it.toLong()) }
        override fun skip(n: Long): Long = super.skip(n).also { add(it) }
    }
}
