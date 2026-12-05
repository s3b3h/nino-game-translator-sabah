// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.packs

import com.ninotranslator.core.packs.GameIds
import com.ninotranslator.core.pool.PoolConfig
import com.ninotranslator.core.reading.live.GameNames
import com.ninotranslator.core.translation.TargetLanguage
import com.ninotranslator.mobile.data.Engine

/**
 * Nino kütüphanesi (Mac `NinoLibrary` + `TranslationNudgeRules` ile aynı kural): kütüphanedeki oyunlar anahtarsız,
 * ücretsiz çevrilir; öbür oyunlar için kullanıcıdan API anahtarı istenir. Ayarlar'daki kütüphane kartı [games] listesini
 * gösterir, ana ekrandaki "Bu oyun kütüphanede yok" kartı [keySuggestionGame] ile çıkar; ikisi aynı listeye bakar.
 * Anahtarsız çeviri (cihaz + havuz) bu kuraldan etkilenmez; yalnız uyarı.
 */
object GameLibrary {
    /** Havuz öncelikli oyun (GTA 6): her dilde ve paket ayarından bağımsız olarak kütüphanededir. */
    const val GTA6_TITLE = "GTA 6"
    private val GTA6 = PackInfo(id = "gta-6", title = GTA6_TITLE, lineCount = 0)

    /**
     * Kütüphanedeki oyunlar: GTA 6 başta, ardından paketler. Paketler yalnız paket ayarı açıkken ve çeviri dilinin
     * paketi varsa (Türkçe, Arapça) sayılır; kapatılan paket sayılmaz. Aynı oyun bir kez, sırası korunur.
     * Sunucuda olup henüz inmemiş paketler de sayılır (oyun tanınınca hizmet onları hemen indirir).
     */
    fun games(packs: List<PackInfo>, packsEnabled: Boolean, targetLanguage: String, disabled: Set<String>): List<PackInfo> {
        val out = mutableListOf(GTA6)
        if (!packsEnabled || TargetLanguage.of(targetLanguage)?.hasPacks != true) return out
        for (p in packs) {
            if (p.title.isBlank() || p.id in disabled || p.ids.any { it in disabled }) continue
            if (out.none { same(it, p) }) out += p
        }
        return out
    }

    /** Kartta gösterilen adlar. */
    fun names(games: List<PackInfo>): List<String> = games.map { it.title.trim() }

    /** Oyun kütüphanede mi: havuz öncelikli oyun ya da listedeki bir paketin oyunu (kimlik ya da ad). */
    fun contains(game: String, games: List<PackInfo>): Boolean {
        if (PoolConfig().isPoolFirstGame(game)) return true
        return games.any { p -> matches(game, p) }
    }

    /** Uyarının ve "kapatıldı" kaydının oyun anahtarı: asıl kimlik ("Grand Theft Auto VI" → "gta-6"). */
    fun key(game: String): String = GameIds.fromAny(game) ?: game.trim().lowercase()

    /**
     * Ana ekrandaki anahtar önerisinin oyunu; gösterilmeyecekse null. Koşullar (Mac `keySuggestionGame`): kurulum bitti,
     * çalışan bir çevrimiçi motor anahtarı yok, örnek oturum değil, bu oturumda gerçekten tanınan bir oyun var, oyun
     * kütüphanede değil ve kullanıcı bu oyun için kartı kapatmadı. Kütüphane listesi yüklenirken ([loading]) gösterilmez.
     */
    fun keySuggestionGame(
        game: String?,
        setupDone: Boolean,
        onlineKeyReady: Boolean,
        demo: Boolean,
        poolFirst: Boolean,
        loading: Boolean,
        games: List<PackInfo>,
        dismissed: Set<String>,
    ): String? {
        val g = game?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        if (!setupDone || onlineKeyReady || demo || poolFirst || loading) return null
        if (key(g) in dismissed || contains(g, games)) return null
        return g
    }

    /**
     * Çevirmen gerçekten bir çevrimiçi motorla mı çalışacak (hizmetin `onlineTranslator` kuralı): motor seçili, anahtarı
     * kayıtlı; DeepL ise çeviri dilini de desteklemeli.
     */
    fun onlineKeyReady(engine: Engine, hasKey: Boolean, targetLanguage: String): Boolean {
        if (engine == Engine.FREE || !hasKey) return false
        return engine != Engine.DEEPL || TargetLanguage.of(targetLanguage) in TargetLanguage.DEEPL_TARGETS
    }

    /** Kartta görünen ad: kütüphanedeki/bilinen oyunun okunur adı, değilse bildirilen ad. */
    fun displayName(game: String): String {
        val k = GameIds.fromAny(game)
        return if (k != null && k in GameIds.NAMES) GameIds.name(k) else game.trim()
    }

    private fun matches(game: String, p: PackInfo): Boolean =
        GameNames.sameGame(game, p.title) || GameIds.same(game, p.id) || p.ids.any { GameIds.same(game, it) }

    private fun same(a: PackInfo, b: PackInfo): Boolean =
        GameNames.sameGame(a.title, b.title) || GameIds.same(a.id, b.id) || GameIds.same(a.title, b.id) || GameIds.same(a.id, b.title)
}
