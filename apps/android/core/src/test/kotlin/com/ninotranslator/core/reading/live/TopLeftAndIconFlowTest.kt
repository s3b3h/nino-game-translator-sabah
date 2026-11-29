// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.link.LinkIcon
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Sol üst ipucu kutusu (NinoCore testTopLeftBox, PauseMenuCornerTests) ve görev şeridinde tuş simgesi akışı. */
class TopLeftAndIconFlowTest {
    private fun p(t: String, l: Double, top: Double, r: Double, b: Double) = LiveLine(t, LiveBox(l, top, r, b))

    private fun crop(name: String, region: LiveRegion): LumaPlane {
        val full = RealFrames.luma(name)
        val r = FrameTrace.crop(region.clamped(), full.width, full.height)!!
        val out = ByteArray(r.width * r.height)
        for (y in 0 until r.height) System.arraycopy(full.data, (r.top + y) * full.rowStride + r.left, out, y * r.width, r.width)
        return LumaPlane(out, r.width, r.height)
    }

    @Test fun topLeftBoxRules() {
        val lines = listOf(p("BROTHER HALLOWAY", 0.03, 0.05, 0.25, 0.08), p("WHO KEEPS THE LANTERN", 0.03, 0.09, 0.30, 0.12))
        assertEquals(2, TopLeftHint.lines(lines).size)
        assertTrue(TopLeftHint.lines(listOf(p("grizzlies", 0.03, 0.05, 0.12, 0.08))).isEmpty())
        assertEquals(1, TopLeftHint.lines(listOf(p("◆ Escape the mine", 0.03, 0.05, 0.25, 0.08))).size)
        assertTrue(TopLeftHint.isMapList(listOf(LiveLine("STORY"), LiveLine("Find the ranch"))))
        assertTrue(TopLeftHint.isMapList(listOf(LiveLine("◆ Ranch"), LiveLine("◆ Mine"))))
        val el = TopLeftHint.element(listOf(p("x", 0.03, 0.05, 0.30, 0.12)), "Feneri tutan")!!
        assertEquals(0.132, el.box.top, 1e-9)
        assertEquals("#1c1c24", el.fill); assertEquals("top-left", el.id)
        assertFalse("tabela çevrilmez", TopLeftHint.translatable("YARD SALE TODAY ONLY"))
        assertTrue(TopLeftHint.translatable("Pull the lever to lower the bridge"))
    }

    /** GTA 6 duraklatma menüsünün sol sütunu (gerçek kare, Vision satırları) sol üst kutu sayılmaz. */
    @Test fun pauseMenuIsNotATopLeftHint() = runBlocking {
        val lines = listOf(p("I Мар", 0.0233, 0.2190, 0.0736, 0.2462), p("• Game", 0.0250, 0.2861, 0.0859, 0.3111),
            p("• Store", 0.0250, 0.3528, 0.0828, 0.3778), p("1 Help", 0.0260, 0.4160, 0.0771, 0.4480),
            p("CHAPTER 2", 0.9062, 0.1246, 0.9813, 0.1504), p("SLAM DUNK", 0.9061, 0.1603, 0.9845, 0.1925),
            p("Retry Checkpoint", 0.8578, 0.2472, 0.9734, 0.2750), p("Restart Mission", 0.8734, 0.3056, 0.9734, 0.3278))
        assertTrue(TopLeftHint.lines(lines).isEmpty())
        val board = ScreenItemBoard(); val asked = ArrayList<String>()
        val n = GameNotices(board, { t -> asked += t; t.map { "TR $it" } }, turkish = true)
        val wide = MapCards.READ_REGION
        val c = crop("gta6-pause-menu-17-38.jpg", wide)
        for (t in 0..3) {
            // Menü ekranı aynı okumada tanınır: köşe okuması (sağ üst bildirim, sol üst kutu, seçim menüsü) hiç yapılmaz.
            assertFalse(n.wide(lines, c, wide, t * 2_000L))
            assertTrue("tur $t: ${board.list()}", board.list().isEmpty())
            assertTrue(n.menuScreen(lines, t * 2_000L + 1))
        }
        assertTrue(asked.toString(), asked.isEmpty())
        // Yalnız sağ sütun okunsa da ("Retry Checkpoint / Restart Mission") bayrak 5 sn içinde ilk ıskada açık kalır.
        val right = lines.drop(4)
        assertFalse(n.wide(right, c, wide, 7_000))
        assertTrue(board.list().toString(), board.list().isEmpty())
        assertTrue(asked.toString(), asked.isEmpty())
        // Menüden çıkınca (ikinci ıska) bayrak kalkar.
        val m = GameNotices(ScreenItemBoard(), { t -> t.map { "TR $it" } }, turkish = true)
        assertTrue(m.menuScreen(lines, 0))
        assertTrue(m.menuScreen(right, 1_500))
        assertFalse(m.menuScreen(right, 3_000))
        assertFalse(m.menuScreen(right, 4_000))
    }

    /** Sol üst kutu iki okumada kararlı çevrilir, menü açılınca hemen kalkar. */
    @Test fun topLeftFlow() = runBlocking {
        val lines = listOf(p("Pull the lever to lower", 0.03, 0.08, 0.28, 0.11), p("the bridge.", 0.03, 0.12, 0.15, 0.15))
        val board = ScreenItemBoard()
        val n = GameNotices(board, { t -> t.map { "Köprüyü indirmek için kolu çek." } }, turkish = true)
        val wide = MapCards.READ_REGION
        val c = crop("gta6-liquor-14-18-08.jpg", wide)
        assertFalse(n.wide(lines, c, wide, 0))
        assertTrue(n.wide(lines, c, wide, 2_000))
        val item = board.list().single()
        assertEquals("Köprüyü indirmek için kolu çek.", item["text"]); assertEquals(GameElement.CORNER, item[GameElement.KIND])
        assertTrue(n.wide(lines, c, wide, 4_000, menuOpen = true))
        assertTrue(board.list().isEmpty())
    }

    /**
     * Gerçek kare (00:26): görev şeridi çevirmene `Hold ⟦T1⟧ to …` gider; çevirmen yer tutucuyu düşürse de (`tuşu`)
     * öğede `⟦T1⟧` ve `icons` = dpad-right; hafızadan gelen gösterim de aynı.
     */
    @Test fun questStripSendsIcon() = runBlocking {
        val band = GameNotices.BAND_REGION
        val strip = LiveLine("Hold ) to interact with your partner", LiveBox(0.3735, 0.9432, 0.6250, 0.9769))
        val asked = ArrayList<String>()
        val board = ScreenItemBoard()
        val n = GameNotices(board, { t -> asked += t; t.map { "Ortağınla etkileşime geçmek için tuşu basılı tut" } }, turkish = true)
        val c = crop("gta6-hold-dpad-00-26-35.jpg", band)
        assertFalse(n.band(listOf(strip), c, band, 0, questLine = 0.90))
        assertTrue(n.band(listOf(strip), c, band, 1_000, questLine = 0.90))
        assertEquals(listOf("Hold ⟦T1⟧ to interact with your partner"), asked)
        val item = GameElement.forTv(board.list()).single()
        assertEquals("Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut", item["text"])
        assertEquals(listOf(LinkIcon("T1", "dpad-right").toMap()), item["icons"])
        assertFalse("aynı öğe yeniden gönderilmez", n.band(listOf(strip), c, band, 2_000, questLine = 0.90))
        assertEquals(1, asked.size)
    }
}
