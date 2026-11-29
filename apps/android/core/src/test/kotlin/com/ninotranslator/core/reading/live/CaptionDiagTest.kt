// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CaptionDiagTest {
    @Test fun countsQuickLinesSameSentenceAndOverlayKinds() {
        val d = CaptionDiag()
        assertNull(d.line(true))
        d.onShow("Get in the car, Lucia.", false, 1_000)
        d.onShow("Get in the car, Lucia. Now!", false, 1_800)   // büyüme, yeni satır olarak: aynı cümle
        d.onShow("Where are we going?", false, 2_500)           // farklı satır 1,5 sn içinde
        d.onShow("Where are we going? Tell me.", true, 2_900)   // yerine geçti: sayılmaz
        d.onClear()
        d.onShow("Okay.", false, 3_200)                          // temizlendikten sonra: sayılmaz
        d.onShow("Fine.", false, 9_000)                          // geç geldi: sayılmaz
        d.onOverlay(setOf("QUEST"), subtitleOnScreen = true)
        d.onOverlay(setOf("QUEST", "MESSAGE"), subtitleOnScreen = true)
        d.onOverlay(emptySet(), subtitleOnScreen = false)
        d.onOverlay(setOf("QUEST"), subtitleOnScreen = false)
        assertEquals("Altyazı: 6 satır, 1,5 sn içinde üst üste 2 (aynı cümle 1), yığma açık · altyazıyla birlikte ekran öğesi: message 1, quest 1",
            d.line(true))
        d.reset()
        assertNull(d.line(false))
    }
}
