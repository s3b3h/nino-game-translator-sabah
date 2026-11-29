// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import com.ninotranslator.mobile.data.ConsoleKind
import com.ninotranslator.mobile.data.FakePrefs
import com.ninotranslator.mobile.data.Settings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

class RoomSignTest {
    private val tr = Locale.forLanguageTag("tr")

    @Test fun latinNameUsesEnglishPatternInCapitals() {
        assertEquals("YUNUS'S GAMING ROOM", RoomSign.text("Yunus", tr))
        // "s" ile biten adda da 'S.
        assertEquals("CHRIS'S GAMING ROOM", RoomSign.text("Chris"))
        // Türkçe büyütme: i → İ.
        assertEquals("İLKER'S GAMING ROOM", RoomSign.text("ilker", tr))
        assertEquals("ILKER'S GAMING ROOM", RoomSign.text("ilker", Locale.ROOT))
    }

    @Test fun arabicNameUsesArabicPattern() {
        assertEquals("غرفة ألعاب أحمد", RoomSign.text("أحمد", tr))
        assertTrue(RoomSign.isArabic("أحمد"))
        assertFalse(RoomSign.isArabic("Ahmed"))
        // Latin harfli ad arayüz Arapça olsa da Latin biçimdedir (biçimi yalnız ad belirler).
        assertEquals("AHMED'S GAMING ROOM", RoomSign.text("Ahmed"))
    }

    @Test fun emptyNameHasNoSign() {
        assertNull(RoomSign.text(null))
        assertNull(RoomSign.text("   \n "))
    }

    @Test fun nameIsCleanedAndLimitedTo16() {
        assertEquals("Yunus Emre", RoomSign.clean("  Yunus \n  Emre "))
        assertEquals(16, RoomSign.clean("abcdefghijklmnopqrstuvwxyz").length)
        assertEquals("abcdefghijklmnop", RoomSign.limit("abcdefghijklmnopqrs"))
        // Emoji gibi iki birimli karakterler yarıdan bölünmez.
        val emoji = "😀".repeat(20)
        assertEquals(16, RoomSign.clean(emoji).codePointCount(0, RoomSign.clean(emoji).length))
    }

    @Test fun askedOnlyInTurkeyOrArabic() {
        assertTrue(RoomSign.eligible("TR", "en", "en"))
        assertTrue(RoomSign.eligible("SA", "en", "en"))
        assertTrue(RoomSign.eligible("AE", "tr", "en"))
        assertTrue(RoomSign.eligible("US", "ar", "en"))
        assertTrue(RoomSign.eligible("DE", "en", "ar"))
        assertTrue(RoomSign.eligible("eg", null, null))
        assertFalse(RoomSign.eligible("US", "en", "en"))
        assertFalse(RoomSign.eligible("DE", "tr", "de"))
        assertFalse(RoomSign.eligible(null, null, null))
    }

    @Test fun askedOnceThenNever() {
        val s = Settings(FakePrefs()) { "tr" }
        assertTrue(RoomSign.shouldAsk(s.roomNameAsked, eligible = true))
        assertFalse(RoomSign.shouldAsk(s.roomNameAsked, eligible = false))
        s.roomNameAsked = true
        assertFalse(RoomSign.shouldAsk(s.roomNameAsked, eligible = true))
    }

    @Test fun signIsOffUntilNamed() {
        val s = Settings(FakePrefs()) { "tr" }
        assertFalse(s.roomSignOn)
        assertNull(s.roomName)
        s.roomName = "Yunus"
        s.roomSignOn = true
        assertEquals("Yunus", s.roomName)
        assertTrue(s.roomSignOn)
    }

    @Test fun suggestionFromDeviceName() {
        assertEquals("Yunus", RoomSign.suggestion("Yunus's Galaxy S23"))
        assertEquals("Ahmet", RoomSign.suggestion("Ahmet’in telefonu"))
        assertEquals("أحمد", RoomSign.suggestion("أحمد"))
        assertEquals("", RoomSign.suggestion("Galaxy S23 Ultra"))
        assertEquals("", RoomSign.suggestion("Pixel 8"))
        assertEquals("", RoomSign.suggestion("SM-S911B", "SM-S911B"))
        assertEquals("", RoomSign.suggestion(null))
    }

    @Test fun signSitsOverTheTv() {
        for (kind in listOf(ConsoleKind.PLAYSTATION, ConsoleKind.XBOX)) {
            val c = LivingRoomGeometry.tvCenterFraction(kind)
            val w = LivingRoomGeometry.tvWidthFraction(kind)
            assertTrue(c in 0.4f..0.55f)
            assertTrue(w in 0.6f..0.75f)
            assertTrue(c - w / 2 >= 0f && c + w / 2 <= 1f)
        }
    }
}
