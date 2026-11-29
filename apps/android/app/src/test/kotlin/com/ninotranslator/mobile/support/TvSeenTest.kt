// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.support

import com.ninotranslator.core.link.ConnectedDisplay
import com.ninotranslator.core.link.DisplayEvent
import com.ninotranslator.core.link.DisplayKind
import com.ninotranslator.core.link.DropReason
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TvSeenTest {
    @Test fun linesNameModelVersionAndPath() {
        TvSeen.resetForTest()
        assertNull(TvSeen.lines(null))
        val old = ConnectedDisplay("legacy:1", "Salon", "192.168.0.5", DisplayKind.LEGACY, "OLED65A1", "4.0.3")
        TvSeen.onEvent(DisplayEvent.Connected(old))
        TvSeen.onEvent(DisplayEvent.Dropped(old, DropReason.NETWORK_LOST, 125_000))
        assertEquals(
            "TV: OLED65A1 · uygulama 4.0.3 · yol 8787 eski TV uygulaması\nKurulan TV uygulaması: lg 4.5.0\nSon TV kopması: 8787 eski TV uygulaması, neden network_lost, 125 sn bağlı kaldı",
            TvSeen.lines("lg 4.5.0"),
        )
        TvSeen.resetForTest()
    }
}
