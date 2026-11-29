// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Ana ekran yerleşimi: dar telefonda taşma yok, tablette sahne dengeli. */
class HomeLayoutTest {
    // Salon görselinin ölçüleri (LivingRoomScene ile aynı): sehpa ortası, fişin sarktığı yer.
    private val ps5CabinetMid = 49f + 1502f / 2f
    private val xboxCabinetMid = 43f + 1580f / 2f
    private val ps5Hang = 1600f
    private val xboxHang = 1646f
    private val totalWidth = HomeLayout.CANVAS_WIDTH + HomeLayout.CANVAS_MARGIN

    /** Fişin en sağ ucu (görsel pikseli): sarkma yeri + kayma + yarım fiş (büyütülmüş, sürüklenirken %8 büyük). */
    private fun plugRight(hang: Float, mid: Float, sceneDp: Float): Float {
        val dpPerPx = HomeLayout.scale(sceneDp)
        val magnify = (0.3f / dpPerPx).coerceIn(1f, 1.6f)
        return hang + HomeLayout.centeringShift(mid) + 18f * magnify * 1.08f
    }

    @Test fun narrowPhoneSceneFitsWidth() {
        for (screen in listOf(320f, 360f, 393f, 412f)) {
            val content = screen - 2 * HomeLayout.sidePadding(screen)
            val scene = HomeLayout.sceneWidth(content, 560f)
            assertEquals(content, scene, 0.01f)
            assertTrue("PS5 fişi $screen dp'de taşıyor", plugRight(ps5Hang, ps5CabinetMid, scene) < totalWidth)
            assertTrue("Xbox fişi $screen dp'de taşıyor", plugRight(xboxHang, xboxCabinetMid, scene) < totalWidth)
            // Priz ışığı (112'lik kare) da sahnede kalır.
            assertTrue(1564f + 56f + HomeLayout.centeringShift(ps5CabinetMid) < totalWidth)
        }
    }

    @Test fun cabinetIsCentered() {
        // Kayma sehpanın ortasını sahnenin ortasına getirir (sınır içinde).
        assertEquals(totalWidth / 2f, ps5CabinetMid + HomeLayout.centeringShift(ps5CabinetMid), 0.01f)
        assertEquals(totalWidth / 2f, xboxCabinetMid + HomeLayout.centeringShift(xboxCabinetMid), 0.01f)
        assertTrue(HomeLayout.centeringShift(2000f) == 0f)
        assertTrue(HomeLayout.centeringShift(0f) == 60f)
    }

    @Test fun tabletSceneLimitedByHeight() {
        // Yatay tablet: içerik 920 dp ama kalan yükseklik 420 dp; sahne yüksekliği aşmaz.
        val scene = HomeLayout.sceneWidth(920f, 420f)
        assertTrue(scene < 920f)
        assertTrue(scene * HomeLayout.CANVAS_HEIGHT / totalWidth <= 420.5f)
        // Dik tablet: genişlik belirler.
        assertEquals(728f, HomeLayout.sceneWidth(728f, 900f), 0.01f)
        // Çok kısa alan: en az 240 dp, ama genişliği aşmaz.
        assertEquals(240f, HomeLayout.sceneWidth(328f, 50f), 0.01f)
        assertEquals(200f, HomeLayout.sceneWidth(200f, 50f), 0.01f)
    }

    @Test fun tvContentReadableOnPhoneAndMacLikeOnTablet() {
        // Telefonda TV ~215 dp: sanal genişlik dar, yazılar Mac'tekinden büyük oranda.
        val phoneTv = 1151f * HomeLayout.scale(328f)
        val phone = HomeLayout.tvVirtualWidth(phoneTv)
        assertTrue(phone in 360f..400f)
        assertTrue("CANLI yazısı en az 6 sp", 11f * phoneTv / phone >= 6f)
        // Tablette Mac'in 588'i.
        assertEquals(588f, HomeLayout.tvVirtualWidth(1151f * HomeLayout.scale(920f)), 0.01f)
    }

    @Test fun stripWideOnlyOnTablets() {
        assertTrue(360f < HomeLayout.WIDE_STRIP)
        assertTrue(728f >= HomeLayout.WIDE_STRIP)
        assertEquals(16f, HomeLayout.sidePadding(360f))
        assertEquals(20f, HomeLayout.sidePadding(800f))
    }
}
