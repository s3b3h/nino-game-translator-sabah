// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Telefon yatay düzeni: hangi öğe büyük kutuda, sekme, kaydırmadan 5 sn sonra dönüş (saf mantık). */
class MirrorFocusTest {
    private val chat = MirrorBox.Chat("chat:Lucia", "Lucia", listOf(MirrorBubble("Selam", false)))
    private val card = MirrorBox.Card("card", "SOY", listOf("Vicki"))
    private val notice = MirrorBox.Notice("message", false, "BuckMe")

    @Test fun newestIsMainOtherIsTab() {
        assertEquals(MirrorFocus.Pick(null, null), MirrorFocus.pick(emptyList(), null))
        assertEquals(MirrorFocus.Pick(chat, null), MirrorFocus.pick(listOf(chat), null))
        val p = MirrorFocus.pick(listOf(card, chat), null)
        assertEquals(card, p.main); assertEquals(chat, p.tab)
    }

    @Test fun tapSwapsAndNewItemResetsChoice() {
        val boxes = listOf(card, chat)
        val c = MirrorFocus.swap(boxes, null)!!
        assertEquals(MirrorFocus.Pick(chat, card), MirrorFocus.pick(boxes, c))
        // Yeniden dokununca geri değişir.
        assertEquals(MirrorFocus.Pick(card, chat), MirrorFocus.pick(boxes, MirrorFocus.swap(boxes, c)))
        // Aynı liste yenilenince (60 sn) seçim durur; yeni öğe gelince en yenisi büyür.
        assertEquals(chat, MirrorFocus.pick(listOf(card, chat), c).main)
        assertEquals(MirrorFocus.Pick(notice, card), MirrorFocus.pick(listOf(notice, card), c))
        // Seçilen öğe gittiyse en yenisi.
        assertEquals(MirrorFocus.Pick(card, null), MirrorFocus.pick(listOf(card), c))
        assertNull(MirrorFocus.swap(listOf(card), null))
    }

    @Test fun scrollReturnsAfterFiveSeconds() {
        val r = ScrollReturn()
        assertTrue(r.mayFollow(0)); assertEquals(0, r.remainingMs(0))
        r.userScrolled(1_000)
        assertFalse(r.mayFollow(5_999)); assertEquals(1, r.remainingMs(5_999))
        assertTrue(r.mayFollow(6_000))
        r.returned()
        assertTrue(r.mayFollow(6_001))
    }
}
