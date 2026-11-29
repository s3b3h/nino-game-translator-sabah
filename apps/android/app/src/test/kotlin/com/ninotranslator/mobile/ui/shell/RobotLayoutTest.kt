// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.shell

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Robot ve "çeviri başladı" balonunun yeri: ana ekranda sol alt (sağdan sola dilde sağ alt), şeridin üstünde. */
class RobotLayoutTest {
    @Test fun homeRobotOnStartSide() {
        // Soldan sağa: sol alt, balon sağında.
        assertTrue(RobotLayout.onLeft(home = true, rtl = false))
        assertTrue(RobotLayout.bubbleOnRight(home = true, rtl = false))
        // Sağdan sola (ar, ur): ayna, sağ alt; balon solunda.
        assertFalse(RobotLayout.onLeft(home = true, rtl = true))
        assertFalse(RobotLayout.bubbleOnRight(home = true, rtl = true))
    }

    @Test fun setupRobotOnEndSide() {
        // Kurulumda Mac gibi bitiş kenarında; balon yine ekranın ortasına doğru.
        assertFalse(RobotLayout.onLeft(home = false, rtl = false))
        assertFalse(RobotLayout.bubbleOnRight(home = false, rtl = false))
        assertTrue(RobotLayout.onLeft(home = false, rtl = true))
        assertTrue(RobotLayout.bubbleOnRight(home = false, rtl = true))
        assertEquals(RobotLayout.SETUP_BOTTOM, RobotLayout.bottom(home = false, stripHeight = 200f), 0.01f)
    }

    @Test fun homeRobotSitsAboveStrip() {
        // Tek satırlık geniş şerit (49 dp), dar telefonda iki/üç satır (120 dp): robot hep şeridin üstünde.
        for (strip in listOf(0f, 49f, RobotLayout.DEFAULT_STRIP, 120f, 180f)) {
            val bottom = RobotLayout.bottom(home = true, stripHeight = strip)
            assertTrue("şerit $strip", bottom >= strip + RobotLayout.STRIP_BOTTOM_PADDING + 8f)
        }
        // Kayan içerik robotun boyu kadar pay bırakır (son öğe robotun altında kalmaz).
        assertTrue(RobotLayout.CONTENT_CLEARANCE >= RobotLayout.SIZE + RobotLayout.ABOVE_STRIP)
    }

    @Test fun bubbleBesideRobotFitsNarrowPhone() {
        // Balon robotun hemen yanında başlar (24 + 60 + 12) ve 320 dp'de bile okunur genişlikte kalır.
        assertEquals(RobotLayout.SIDE + RobotLayout.SIZE + RobotLayout.GAP, RobotLayout.BUBBLE_INSET, 0.01f)
        assertTrue(RobotLayout.bubbleRoom(320f) >= 180f)
        assertTrue(RobotLayout.bubbleRoom(412f) >= 250f)
    }
}
