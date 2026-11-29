// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

/**
 * Altyazının ekran öğesi olarak ikinci kez gitmesini önleyen son süzgeç (4.5.1: GTA 6'da altyazı hem altta hem
 * ortada, vurgulu kopya olarak görünüyordu). Köşe/şerit/ipucu/kart öğelerinden kutusu ekrandaki (ya da o an okunan)
 * altyazının kutusuyla örtüşen ya da yazısı altyazının çevirisiyle aynı olanlar atılır. Telefon ve harita öğeleri
 * ([GameElement.KIND] taşımayanlar ya da bu türlerden olmayanlar) dokunulmaz.
 */
object SubtitleEcho {
    private val GUARDED = setOf(GameElement.QUEST_STRIP, GameElement.CORNER, GameElement.HINT, GameElement.MESSAGE_CARD, GameElement.CALL_CARD)

    fun drop(items: List<Map<String, Any?>>, subtitleBoxes: List<LiveBox>, translations: List<String>): List<Map<String, Any?>> {
        if (subtitleBoxes.isEmpty() && translations.isEmpty()) return items
        val keys = translations.map(::key).filter { it.length >= 6 }
        return items.filterNot { item ->
            if (item[GameElement.KIND] !in GUARDED) return@filterNot false
            val text = item["text"] as? String
            if (text != null) {
                val k = key(text)
                if (k.length >= 6 && keys.any { it == k || (k.length >= 12 && (it.contains(k) || k.contains(it))) }) return@filterNot true
            }
            val b = boxOf(item["box"]) ?: return@filterNot false
            subtitleBoxes.any { overlaps(b, it) }
        }
    }

    /** Yatayda kesişir ve dikeyde küçük kutunun en az yarısı örtüşür. */
    fun overlaps(a: LiveBox, b: LiveBox): Boolean {
        val w = minOf(a.right, b.right) - maxOf(a.left, b.left)
        val h = minOf(a.bottom, b.bottom) - maxOf(a.top, b.top)
        if (w <= 0 || h <= 0) return false
        return h >= 0.5 * minOf(a.height, b.height)
    }

    private fun key(s: String): String = buildString { s.lowercase().forEach { if (it.isLetterOrDigit()) append(it) } }

    private fun boxOf(v: Any?): LiveBox? {
        val m = v as? Map<*, *> ?: return null
        fun d(k: String) = (m[k] as? Number)?.toDouble()
        return LiveBox(d("left") ?: return null, d("top") ?: return null, d("right") ?: return null, d("bottom") ?: return null)
    }
}
