// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.settings

import com.ninotranslator.mobile.ui.screens.settings.SettingsSections.ConnectionCard as Card
import com.ninotranslator.mobile.data.SubtitleTarget
import com.ninotranslator.mobile.packs.GameLibrary
import com.ninotranslator.mobile.packs.PackInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsSectionsTest {
    @Test fun sectionOrder() {
        // Mac sırası: [Bağlantı, PS5 şifresi] [Görünüş, Çeviri] [Gösterim] [Sistem durumu … Nino hakkında] [Sıfırla].
        assertEquals(
            listOf(
                listOf(SettingsSection.CONNECTION, SettingsSection.PASSCODE),
                listOf(SettingsSection.APPEARANCE, SettingsSection.AREA, SettingsSection.TRANSLATION),
                listOf(SettingsSection.DISPLAY),
                listOf(SettingsSection.HEALTH, SettingsSection.UPDATES, SettingsSection.ASK_NINO, SettingsSection.REPORT,
                    SettingsSection.ABOUT),
                listOf(SettingsSection.RESET),
            ),
            SettingsSections.groups,
        )
        // Gizli olmayan her bölüm listede bir kez; Arayüz gizli.
        val shown = SettingsSection.entries.filterNot { it.isTuckedAway }
        assertEquals(shown.toSet(), SettingsSections.groups.flatten().toSet())
        assertEquals(shown.size, SettingsSections.groups.flatten().size)
        assertEquals(listOf(SettingsSection.INTERFACE), SettingsSection.entries.filter { it.isTuckedAway })
    }

    @Test fun ownScreens() {
        assertEquals(setOf(SettingsSection.HEALTH, SettingsSection.ASK_NINO, SettingsSection.REPORT),
            SettingsSection.entries.filter { it.opensOwnScreen }.toSet())
    }

    @Test fun parse() {
        assertEquals(SettingsSection.ABOUT, SettingsSection.parse("ABOUT"))
        assertNull(SettingsSection.parse(null))
        assertNull(SettingsSection.parse("GTA6"))
    }

    @Test fun connectionCards() {
        // Gösterim Bağlantı'dan çıktı, kendi bölümünde.
        // Altyazının yeri de kendi bölümünde.
        assertEquals(listOf(Card.CONSOLE, Card.TV), SettingsSections.connectionCards(xbox = false))
        assertEquals(listOf(Card.CONSOLE, Card.TV, Card.XBOX), SettingsSections.connectionCards(xbox = true))
    }

    @Test fun outputOrder() {
        assertEquals(listOf(SubtitleTarget.TV, SubtitleTarget.PHONE, SubtitleTarget.BOTH), SettingsSections.outputs)
    }

    @Test fun libraryNamesUnique() {
        val names = GameLibrary.names(GameLibrary.games(listOf(PackInfo("a", "GTA V", 10), PackInfo("b", "gta v ", 5),
            PackInfo("c", "Red Dead Redemption 2", 3), PackInfo("d", " ", 1)), packsEnabled = true, targetLanguage = "tr", disabled = emptySet()))
        assertEquals(listOf("GTA 6", "GTA V", "Red Dead Redemption 2"), names)
        assertFalse(names.isEmpty())
        assertTrue("GTA V" in names)
    }
}
