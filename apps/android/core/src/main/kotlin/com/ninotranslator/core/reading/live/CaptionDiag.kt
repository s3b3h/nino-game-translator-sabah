// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

/**
 * "İki çeviri görünüyor" bildirimleri için sayaç (yalnız sorun bildirimine; metin yazılmaz). TV'de ikinci yazı üç yoldan
 * gelebilir: (1) yeni satır 1,5 sn içinde gelir ve önceki üstte kalır (yığma, tv-web caption.js STACK_MS), (2) aynı
 * cümlenin ikinci okuması yerine geçmeden yeni satır olarak gider, (3) ekran öğesi (görev şeridi, mesaj kartı, telefon…)
 * altyazı ekrandayken çıkar. Hangisi olduğu sonraki bildirimde bu satırdan okunur.
 */
class CaptionDiag(private val stackMs: Long = 1_500) {
    private var lastAt = Long.MIN_VALUE / 2
    private var lastSource: String? = null
    private var lastCleared = true
    private var stacked = 0
    private var sameStacked = 0
    private var lines = 0
    private val overlay = java.util.TreeMap<String, Int>()
    private var shownKinds = emptySet<String>()

    @Synchronized fun onShow(source: String, replaces: Boolean, nowMs: Long) {
        lines++
        val prev = lastSource
        if (!replaces && !lastCleared && prev != null && nowMs - lastAt < stackMs && LiveText.key(prev) != LiveText.key(source)) {
            stacked++
            if (LiveStabilizer.isGrowthOrCorrection(prev, source) || LiveTranslationQueue.isReread(source, prev) ||
                LiveTranslationQueue.isReread(prev, source)) sameStacked++
        }
        lastAt = nowMs
        lastSource = source
        lastCleared = false
    }

    @Synchronized fun onClear() { lastCleared = true }

    /** Ekran öğeleri listesi değişti; altyazı ekrandayken yeni çıkan tür sayılır. */
    @Synchronized fun onOverlay(kinds: Set<String>, subtitleOnScreen: Boolean) {
        if (subtitleOnScreen) (kinds - shownKinds).forEach { overlay[it] = (overlay[it] ?: 0) + 1 }
        shownKinds = kinds
    }

    /** Bildirim satırı; hiç satır yoksa null. */
    @Synchronized fun line(stackOn: Boolean): String? {
        if (lines == 0 && overlay.isEmpty()) return null
        val parts = ArrayList<String>()
        parts += "Altyazı: $lines satır, 1,5 sn içinde üst üste $stacked (aynı cümle $sameStacked), yığma ${if (stackOn) "açık" else "kapalı"}"
        if (overlay.isNotEmpty()) parts += "altyazıyla birlikte ekran öğesi: " + overlay.entries.joinToString(", ") { "${it.key.lowercase()} ${it.value}" }
        return parts.joinToString(" · ")
    }

    @Synchronized fun reset() {
        lastAt = Long.MIN_VALUE / 2; lastSource = null; lastCleared = true
        stacked = 0; sameStacked = 0; lines = 0; overlay.clear(); shownKinds = emptySet()
    }
}
