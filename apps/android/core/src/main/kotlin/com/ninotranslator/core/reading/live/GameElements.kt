// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.reading.TextSimilarity

/**
 * TV'ye `screen` öğesi olarak giden oyun içi öğe (NinoCore `GameReading.ScreenElement`): mesaj/arama kartı, görev
 * şeridi, sağ üst bildirim, seçim menüsü satırı. Kutu kareye göre (0–1). [item] protokol biçimini (tv.md `screen`)
 * verir; türü telefon tam ekranı için [KIND] anahtarında taşır, TV'ye gitmeden [forTv] ile atılır.
 */
data class GameElement(
    val kind: String,
    val id: String,
    val box: LiveBox,
    val text: String,
    val line: Double,
    val fill: String? = null,
    val ink: String? = null,
    val alpha: Double? = null,
    val frost: Boolean = false,
    val side: Boolean = false,
    val italic: Boolean = false,
    /** [text] içindeki `⟦T1⟧` yer tutucularının tuş simgeleri (protokol "Tuş simgeleri"); boşsa alan yazılmaz. */
    val icons: List<com.ninotranslator.core.link.LinkIcon> = emptyList(),
) {
    fun item(): Map<String, Any?> {
        val m = linkedMapOf<String, Any?>("text" to text, "box" to ScreenPlan.box(box), "line" to line)
        if ('\n' in text) m["paragraphs"] = true
        if (italic) m["italic"] = true
        fill?.let { m["fill"] = it }
        ink?.let { m["ink"] = it }
        alpha?.let { m["alpha"] = it }
        if (side) m["side"] = true
        if (frost) m["frost"] = true
        com.ninotranslator.core.link.LinkIcon.encode(icons)?.let { m["icons"] = it }
        m[KIND] = kind
        return m
    }

    /** Aynı yazı ve en çok [tol] oynayan kutu: TV'ye yeniden gönderilmesin diye eski öğe kalır. */
    fun near(o: GameElement?, tol: Double = 0.02): Boolean = o != null && o.kind == kind && o.text == text &&
        o.icons.map { it.id to it.name } == icons.map { it.id to it.name } &&
        kotlin.math.abs(o.box.left - box.left) < tol && kotlin.math.abs(o.box.top - box.top) < tol &&
        kotlin.math.abs(o.box.right - box.right) < tol && kotlin.math.abs(o.box.bottom - box.bottom) < tol

    companion object {
        /** Telefon tam ekranı için öğe türü (protokolde yok). */
        const val KIND = "kind"
        const val MESSAGE_CARD = "messageCard"
        const val CALL_CARD = "callCard"
        const val QUEST_STRIP = "questStrip"
        const val CORNER = "corner"
        const val HINT = "hint"

        /** Koyu buzlu kutu (köşe). */
        fun darkFrost(kind: String, id: String, box: LiveBox, text: String, line: Double) =
            GameElement(kind, id, box, text, line, fill = "#1c1c24", ink = "#f2f2f5", alpha = 0.62, frost = true, side = true)

        /** Açık buzlu kutu (mesaj kartı). */
        fun lightFrost(kind: String, id: String, box: LiveBox, text: String, line: Double) =
            GameElement(kind, id, box, text, line, fill = "#eef0f5", ink = "#1c1c1e", alpha = 0.72, frost = true, side = true)

        /** TV'ye giden liste: [KIND] atılır. */
        fun forTv(items: List<Map<String, Any?>>): List<Map<String, Any?>> = items.map { if (KIND in it) it - KIND else it }
    }
}

/** NinoCore `GameReading.Text` / `Filters` yardımcılarının karşılığı (oyun öğeleri için). */
internal object GameWords {
    private val WS = Regex("\\s+")
    private val HINT_SPLIT = Regex("[\\s+/]+")

    /** Tuş simgesi okumaları (NinoCore `Filters.buttons`). */
    val BUTTONS: Set<String> = setOf(
        "L1", "L2", "L3", "R1", "R2", "R3", "TOUCHPAD", "OPTIONS",
        "✕", "×", "⨯", "✖", "○", "◯", "●", "□", "▢", "◻", "■", "△", "▲", "⨂",
        "&", "®", "©", "@", "⊗", "Ⓧ", "ⓧ", "L", "R", "LZ", "RZ", "LI", "RI", "L7", "R7", "*",
        "↑", "↓", "←", "→", "✜", "▦", "◆",
    )

    /** Çeviriden atılan simgeler (NinoCore `ScreenGroups.iconTokens`). */
    val ICONS: Set<String> = BUTTONS - setOf("L", "R", "&", "@", "*", "LI", "RI")

    fun words(t: String): List<String> = t.split(WS).filter { it.isNotEmpty() }
    fun keyWords(t: String): List<String> = LiveText.key(t).split(' ').filter { it.isNotEmpty() }
    fun hasLower(t: String) = t.any { it.isLowerCase() }
    fun letters(t: String) = t.count { it.isLetter() }
    fun squeeze(t: String) = words(t).joinToString(" ")
    fun withoutIcons(t: String) = words(t).filter { it !in ICONS }.joinToString(" ")

    fun ratio(a: String, b: String): Double {
        val x = LiveText.key(a); val y = LiveText.key(b)
        return if (x.isEmpty() || y.isEmpty()) 0.0 else TextSimilarity.ratioOfKeys(x, y)
    }

    fun median(v: List<Double>): Double? {
        if (v.isEmpty()) return null
        val s = v.sorted()
        return if (s.size % 2 == 1) s[s.size / 2] else (s[s.size / 2 - 1] + s[s.size / 2]) / 2
    }

    /** Satırı boşluk, `+` ve `/` ile parçalara ayırır; parantezler atılır. */
    fun hintParts(t: String): List<String> = t.split(HINT_SPLIT).map { it.trim('(', ')', '[', ']', '{', '}') }.filter { it.isNotEmpty() }

    fun isUpperWord(s: String) = s.isNotEmpty() && s.all { it.isLetter() && it.isUpperCase() }

    fun intersects(a: LiveBox, b: LiveBox, pad: Double = 0.0) =
        a.left < b.right + pad && a.right > b.left - pad && a.top < b.bottom + pad && a.bottom > b.top - pad

    /** Kutuya sığan satır sayısı (harf genişliği boy × çarpan × 9/16, satırda en az 12 harf). */
    fun lineCount(text: String, width: Double, lineHeight: Double, letterFactor: Double = 0.5): Int {
        val perLine = maxOf(12, (width / maxOf(1e-6, lineHeight * letterFactor * 9 / 16)).toInt())
        return maxOf(1, kotlin.math.ceil(text.length.toDouble() / perLine).toInt())
    }
}
