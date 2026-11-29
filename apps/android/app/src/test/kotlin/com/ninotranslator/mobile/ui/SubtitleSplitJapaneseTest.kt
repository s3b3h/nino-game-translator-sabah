// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Telefon altyazı ekranı: Japonca (boşluksuz) satır harf bazında bölünür; glif yereli `ja`. */
class SubtitleSplitJapaneseTest {
    @Test fun japaneseLineIsSplitWithoutSpaces() {
        val text = "上の階で足音がする。音を立てるな。地図を持って、桟橋で落ち合おう！"
        val (body, ratio) = SubtitleSplit.split(text)
        assertTrue(body, '\n' in body)
        assertEquals(text, body.replace("\n", ""))
        assertTrue(ratio in 0.75f..1f)
    }

    @Test fun latinLinesUnchanged() {
        assertEquals("Short line." to 1f, SubtitleSplit.split("Short line."))
        val (body, _) = SubtitleSplit.split("We cannot hold this door any longer, we need to leave right now.")
        assertTrue(body.split('\n').all { it.isNotEmpty() && !it.startsWith(" ") })
    }

    @Test fun localeOnlyForJapanese() {
        assertEquals("ja", subtitleLocale("ja")?.get(0)?.language)
        assertNull(subtitleLocale("tr"))
        assertNull(subtitleLocale(null))
    }
}
