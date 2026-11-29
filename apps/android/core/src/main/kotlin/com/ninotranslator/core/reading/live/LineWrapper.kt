// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.translation.TargetLanguage

/** Telefondaki altyazı ekranı için satır kaydırma (okuma.md 14). */
object LineWrapper {
    const val MAX_CHARS = 42
    const val MAX_LINES = 3
    const val MIN_SCALE = 0.75
    const val MIN_PHONE_MS = 1200L

    data class Wrapped(val lines: List<String>, val scale: Double) {
        val text: String get() = lines.joinToString("\n")
    }

    fun wrap(text: String, maxChars: Int = MAX_CHARS, maxLines: Int = MAX_LINES): Wrapped {
        if (width(text) <= maxChars || text.contains('\n')) return Wrapped(listOf(text), 1.0)
        val spaceless = isSpaceless(text)
        val words = if (spaceless) spacelessUnits(text) else units(text)
        var best: List<String>? = null
        for (n in 2..maxLines) {
            val c = balanced(words, n, spaceless) ?: continue
            best = c
            if (c.maxOf(::width) <= maxChars) return Wrapped(c, 1.0)
        }
        val lines = best ?: listOf(text)
        val longest = lines.maxOf(::width)
        return Wrapped(lines, (maxChars.toDouble() / longest).coerceIn(MIN_SCALE, 1.0))
    }

    /** Sözcük arasında boşluk olmayan yazı (Japonca): harf harf bölünür. */
    fun isSpaceless(text: String): Boolean = text.codePoints().anyMatch(TargetLanguage::isJapanese)

    /** Görünen genişlik: tam genişlikli (Doğu Asya) harf iki, diğerleri bir sayılır. */
    fun width(text: String): Int = text.codePoints().map { if (isWide(it)) 2 else 1 }.sum()

    private fun isWide(cp: Int) = cp in 0x1100..0x115F || (cp in 0x2E80..0xA4CF && cp != 0x303F) || cp in 0xAC00..0xD7A3 ||
        cp in 0xF900..0xFAFF || cp in 0xFE30..0xFE4F || cp in 0xFF00..0xFF60 || cp in 0xFFE0..0xFFE6 || cp in 0x20000..0x3FFFD

    /** Satır başına gelmeyen işaretler (kapanış, küçük kana, uzatma) ve satır sonunda kalmayan açılışlar. */
    private const val NO_LINE_START = "、。，．・：；！？!?,.)]）］｝〕〉》」』】〙〗ー〜…‥ぁぃぅぇぉっゃゅょゎゕゖァィゥェォッャュョヮヵヶㇰㇱㇲㇳㇴㇵㇶㇷㇸㇹㇺㇻㇼㇽㇾㇿ々ゝゞヽヾ"
    private const val NO_LINE_END = "(（［｛〔〈《「『【〘〖"
    private const val BREAK_AFTER = "、。！？!?，．"

    /**
     * Boşluksuz yazının parçaları: her geniş harf bir parça; Latin/rakam dizisi (PS5, ⟦T1⟧) bölünmez; boşluk önceki parçaya
     * eklenir; kapanış işaretleri öncekine, açılış işaretleri sonrakine yapışır; konuşan adı ("ARTHUR:") sonraki parçayla kalır.
     */
    private fun spacelessUnits(text: String): List<String> {
        val atoms = ArrayList<String>()
        var latin = StringBuilder()
        fun flush() { if (latin.isNotEmpty()) { atoms += latin.toString(); latin = StringBuilder() } }
        var i = 0
        while (i < text.length) {
            val cp = text.codePointAt(i)
            val ch = String(Character.toChars(cp))
            when {
                Character.isWhitespace(cp) -> { flush(); if (atoms.isNotEmpty()) atoms[atoms.size - 1] = atoms.last() + ch }
                cp >= 0x80 && (isWide(cp) || ch in NO_LINE_START || ch in NO_LINE_END) -> { flush(); atoms += ch }
                else -> latin.append(ch)
            }
            i += ch.length
        }
        flush()
        // Yapıştırma: kapanış öncekine, açılış sonrakine.
        val out = ArrayList<String>()
        var pending = ""
        for (a in atoms) {
            val head = a.trimEnd()
            when {
                head.isNotEmpty() && head in NO_LINE_END -> pending += a
                out.isNotEmpty() && pending.isEmpty() && head.isNotEmpty() && head.all { it in NO_LINE_START } -> out[out.size - 1] = out.last() + a
                else -> { out += pending + a; pending = "" }
            }
        }
        if (pending.isNotEmpty()) { if (out.isEmpty()) out += pending else out[out.size - 1] = out.last() + pending }
        // Konuşan adı: "ARTHUR:" (ya da "ARTHUR：") ve sonraki parça bir arada.
        val sp = SpeakerPrefix.parse(text) ?: return out
        val labelEnd = text.indexOfFirst { it == ':' || it == '：' } + 1
        var taken = 0; var k = 0
        while (k < out.size && taken < labelEnd) { taken += out[k].length; k++ }
        if (sp.name.isEmpty() || k >= out.size) return out
        return listOf(out.subList(0, k + 1).joinToString("")) + out.drop(k + 1)
    }

    /** Sözcükler; konuşan adı ("ARTHUR:") sonraki sözcükle birlikte tutulur. */
    private fun units(text: String): List<String> {
        val t = LiveText.tokens(text)
        val sp = SpeakerPrefix.parse(text)
        if (sp == null || t.size < 2) return t
        val nameWords = sp.name.split(' ').size
        if (t.size <= nameWords) return t
        return listOf(t.subList(0, nameWords + 1).joinToString(" ")) + t.drop(nameWords + 1)
    }

    /**
     * En uzun satırı en kısa yapan bölme; eşitlikte kareler toplamı küçük olan. Boşluksuz yazıda parçalar boşluksuz
     * birleşir ve 、。！？ sonrasındaki bölme iki tam genişlikli harf kadar öne geçer.
     */
    private fun balanced(words: List<String>, n: Int, spaceless: Boolean = false): List<String>? {
        if (words.size < n) return null
        var best: List<String>? = null
        var bestMax = Int.MAX_VALUE; var bestSq = Long.MAX_VALUE
        fun consider(lines: List<String>) {
            val widths = lines.map(::width)
            val bonus = if (spaceless) lines.dropLast(1).count { l -> l.isNotEmpty() && l.last() in BREAK_AFTER } * 8 else 0
            val mx = widths.maxOf { it } * (if (spaceless) 2 else 1) - bonus
            val sq = widths.sumOf { it.toLong() * it }
            if (mx < bestMax || (mx == bestMax && sq < bestSq)) { best = lines; bestMax = mx; bestSq = sq }
        }
        fun join(a: Int, b: Int) =
            if (spaceless) words.subList(a, b).joinToString("").trim() else words.subList(a, b).joinToString(" ")
        if (n == 2) for (i in 1 until words.size) consider(listOf(join(0, i), join(i, words.size)))
        else for (i in 1 until words.size - 1) for (j in i + 1 until words.size)
            consider(listOf(join(0, i), join(i, j), join(j, words.size)))
        return best
    }

    /** Telefon ekranındaki süre: bildirilen (en az 1200 ms) ya da en çok 8000, 2000 + harf × 60. */
    fun phoneDisplayMs(text: String, reportedMs: Long? = null): Long =
        reportedMs?.coerceAtLeast(MIN_PHONE_MS) ?: LiveTranslationQueue.lateDisplayMs(text)
}
