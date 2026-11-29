// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.support

import com.ninotranslator.core.link.ConnectedDisplay
import com.ninotranslator.core.link.DisplayEvent
import com.ninotranslator.core.link.DisplayKind

/**
 * Sorun bildirimine giden TV bilgisi: bu açılışta bağlanan TV'ler (model, TV uygulamasının sürümü, bağlantı yolu) ve son
 * kopmanın nedeni. Böylece TV sorunları ayrılabilir (eski uygulama 8787'den, yenisi 47800'den bağlanır). Ad ve adres yazılmaz.
 */
object TvSeen {
    private data class Seen(val kind: DisplayKind, val model: String?, val appVersion: String?)

    private val seen = LinkedHashMap<String, Seen>()
    @Volatile private var lastDrop: String? = null

    @Synchronized fun onEvent(e: DisplayEvent) {
        when (e) {
            is DisplayEvent.Connected -> { seen.remove(e.display.key); seen[e.display.key] = of(e.display); trim() }
            is DisplayEvent.Dropped -> lastDrop = "${path(e.display.kind)}, neden ${e.reason.name.lowercase()}, ${e.afterMs / 1000} sn bağlı kaldı"
            else -> Unit
        }
    }

    private fun of(d: ConnectedDisplay) = Seen(d.kind, d.model, d.appVersion)

    private fun trim() { while (seen.size > 4) seen.remove(seen.keys.first()) }

    /** Bağlantı yolu: 47800 (Android TV ya da web TV) ya da 8787 (eski TV uygulaması). */
    fun path(k: DisplayKind): String = when (k) {
        DisplayKind.ANDROID_TV -> "47800 Android TV"
        DisplayKind.WEB_TV -> "47800 web TV"
        DisplayKind.LEGACY -> "8787 eski TV uygulaması"
    }

    /** `TV: <model> · uygulama <sürüm> · yol <…>` satırları; [installed] kurulum kaydı (marka ve sürüm). Hiçbiri yoksa null. */
    @Synchronized fun lines(installed: String?): String? {
        val out = ArrayList<String>()
        for (s in seen.values.reversed()) {
            out += listOfNotNull("TV: ${s.model ?: "model bilinmiyor"}", "uygulama ${s.appVersion ?: "sürüm bilinmiyor"}", "yol ${path(s.kind)}").joinToString(" · ")
        }
        installed?.let { out += "Kurulan TV uygulaması: $it" }
        lastDrop?.let { out += "Son TV kopması: $it" }
        return out.takeIf { it.isNotEmpty() }?.joinToString("\n")
    }

    @Synchronized fun resetForTest() { seen.clear(); lastDrop = null }
}
