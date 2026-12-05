// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.packs

import com.ninotranslator.mobile.data.Engine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class GameLibraryTest {
    private val packs = listOf(
        PackInfo("pool-grand-theft-auto-vi", "Grand Theft Auto VI", 100),
        PackInfo("pool-red-dead-redemption-2", "Red Dead Redemption 2", 50, ids = listOf("pool-red-dead-redemption-2", "rdr2-old")),
        PackInfo("pool-ghost-of-yotei", "Ghost of Yōtei", 20),
    )

    private fun lib(enabled: Boolean = true, target: String = "tr", disabled: Set<String> = emptySet()) =
        GameLibrary.games(packs, enabled, target, disabled)

    private fun hint(
        game: String?, games: List<PackInfo> = lib(), setupDone: Boolean = true, key: Boolean = false, demo: Boolean = false,
        poolFirst: Boolean = false, loading: Boolean = false, dismissed: Set<String> = emptySet(),
    ) = GameLibrary.keySuggestionGame(game, setupDone, key, demo, poolFirst, loading, games, dismissed)

    @Test fun libraryListsGta6FirstThenPacksOnce() {
        assertEquals(listOf("GTA 6", "Red Dead Redemption 2", "Ghost of Yōtei"), GameLibrary.names(lib()))
    }

    @Test fun packsCountOnlyWhenEnabledAndLanguageHasPacks() {
        assertEquals(listOf("GTA 6"), GameLibrary.names(lib(enabled = false)))
        assertEquals(listOf("GTA 6"), GameLibrary.names(lib(target = "ja")))
        assertEquals(3, lib(target = "ar").size)
        assertEquals(listOf("GTA 6", "Ghost of Yōtei"), GameLibrary.names(lib(disabled = setOf("rdr2-old"))))
    }

    @Test fun unknownGameGetsHint() {
        assertEquals("Elden Ring", hint("Elden Ring"))
    }

    @Test fun libraryGamesGetNoHint() {
        // GTA 6 her zaman kütüphanede (havuz öncelikli), paket dili olmasa da.
        assertNull(hint("Grand Theft Auto VI", lib(target = "ja")))
        assertNull(hint("gta-6", lib(enabled = false)))
        // Paket oyunu: adla, kimlikle ya da eski paket kimliğiyle.
        assertNull(hint("Red Dead Redemption II"))
        assertNull(hint("red-dead-redemption-2"))
        assertNull(hint("Ghost of Yotei"))
    }

    @Test fun listAndRuleAgree() {
        // Kütüphane listesindeki her oyun için uyarı çıkmaz; listede olmayan paket oyunu (paketler kapalı) için çıkar.
        for (name in GameLibrary.names(lib())) assertNull(name, hint(name))
        assertEquals("Red Dead Redemption 2", hint("Red Dead Redemption 2", lib(enabled = false)))
        assertEquals("Red Dead Redemption 2", hint("Red Dead Redemption 2", lib(target = "ja")))
        assertEquals("Red Dead Redemption 2", hint("Red Dead Redemption 2", lib(disabled = setOf("pool-red-dead-redemption-2"))))
    }

    @Test fun conditionsSuppressHint() {
        assertNull(hint(null))
        assertNull(hint("  "))
        assertNull(hint("Elden Ring", setupDone = false))
        assertNull(hint("Elden Ring", key = true))
        assertNull(hint("Elden Ring", demo = true))
        assertNull(hint("Elden Ring", poolFirst = true))
        assertNull(hint("Elden Ring", loading = true))
    }

    @Test fun dismissIsPerGameByCanonicalId() {
        val key = GameLibrary.key("Elden Ring")
        assertEquals("elden-ring", key)
        assertNull(hint("ELDEN RING", dismissed = setOf(key)))
        assertEquals("Hades II", hint("Hades II", dismissed = setOf(key)))
    }

    @Test fun onlineKeyReadyFollowsService() {
        assertFalse(GameLibrary.onlineKeyReady(Engine.FREE, true, "tr"))
        assertFalse(GameLibrary.onlineKeyReady(Engine.GEMINI, false, "tr"))
        assertTrue(GameLibrary.onlineKeyReady(Engine.GEMINI, true, "hi"))
        assertTrue(GameLibrary.onlineKeyReady(Engine.DEEPL, true, "tr"))
        // DeepL Hintçeyi desteklemez: motor kullanılmaz, uyarı yerinde kalır.
        assertFalse(GameLibrary.onlineKeyReady(Engine.DEEPL, true, "hi"))
    }

    @Test fun displayNameUsesKnownNames() {
        assertEquals("GTA 6", GameLibrary.displayName("grand-theft-auto-vi"))
        assertEquals("Elden Ring", GameLibrary.displayName(" Elden Ring "))
    }
}
