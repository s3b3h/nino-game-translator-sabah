// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * 4.5.4 "çift altyazı" (e2022065, f4da6dcb ekran görüntüleri): GTA'nın ortalanmış alt altyazısı harita kartı sanılıp
 * ortada kırmızı çizgili kutuda ikinci kez çiziliyordu.
 */
class MapCardSubtitleTest {
    // Ekran görüntüsündeki gibi: ortalı, altta, uzunca bir cümle (sol kenar 0,30'un sağında).
    private val subtitle = LiveLine("Even if you're not a member you still get a Manifestick.", LiveBox(0.31, 0.88, 0.69, 0.92))

    @Test fun centeredBottomSubtitleIsNotAMapCard() {
        assertNull(MapCards.find(listOf(subtitle)))
        assertNull(MapCards.find(listOf(LiveLine("I used to have some, but I don't have any left now.", LiveBox(0.33, 0.80, 0.67, 0.84)))))
    }

    @Test fun realCardInTheMiddleStillFound() {
        val card = listOf(
            LiveLine("DEPOSIT CASH INTO BUCKME", LiveBox(0.62, 0.40, 0.85, 0.42)),
            LiveLine("Use the index or BuckMe to find nearby ATMs", LiveBox(0.62, 0.43, 0.88, 0.455)),
        )
        val found = MapCards.find(card + subtitle)
        assertNotNull(found)
        assertEquals("DEPOSIT CASH INTO BUCKME", found!!.title)
        assertEquals(1, found.sentences.size)
    }

    @Test fun linesTheSubtitleReaderHasAreDropped() {
        val other = LiveLine("Use the index or BuckMe to find nearby ATMs", LiveBox(0.62, 0.43, 0.88, 0.455))
        // Kutusu altyazı kutusuyla örtüşen satır.
        assertEquals(listOf(other), MapCards.withoutSubtitle(listOf(subtitle, other), listOf(LiveBox(0.30, 0.875, 0.70, 0.925)), emptyList()))
        // Kutu yok ama metin aynı (kırpık okuma da).
        val moved = subtitle.copy(box = LiveBox(0.40, 0.50, 0.70, 0.53))
        assertEquals(listOf(other), MapCards.withoutSubtitle(listOf(moved, other), emptyList(), listOf("Even if you're not a member, you still get a Manifestick.")))
        // Altyazı yoksa hiçbir şey atılmaz.
        assertEquals(listOf(subtitle, other), MapCards.withoutSubtitle(listOf(subtitle, other), emptyList(), emptyList()))
    }
}
