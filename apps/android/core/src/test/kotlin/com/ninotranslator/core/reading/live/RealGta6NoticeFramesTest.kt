// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Kullanıcının GTA 6 kareleri (23 Kasım 00:29, 1280 genişlik; NinoCore GTA6NotificationTests ve MapCardCoverTests
 * kareleri): sağ altta BuckMe bildirimi, sağ üstte "Map updated", ortada Lucia seçim menüsü, harita ekranında pembe
 * "docks". JVM'de OCR olmadığı için satırlar karedeki yazıdan elle yazıldı (NinoCore'un ölçtüğü kutularla); iz,
 * kalkma histerezisi ve vurgu rengi gerçek piksellerle.
 */
class RealGta6NoticeFramesTest {
    private fun p(t: String, x0: Int, y0: Int, x1: Int, y1: Int) = LiveLine(t, LiveBox(x0 / 1280.0, y0 / 720.0, x1 / 1280.0, y1 / 720.0))

    private val mapUpdated = p("b Map updated O", 1090, 184, 1258, 204)

    /** bm-00-29-13-394 ve 15-457: ilk BuckMe bildirimi. */
    private val buck1 = listOf(
        p("BuckMe", 1052, 586, 1108, 601),
        p("Your new FAMILY SAVINGS goal", 1020, 614, 1241, 631),
        p("is \$100,000. Hit this target to", 1020, 634, 1224, 650),
        p("increase your next interest", 1020, 653, 1205, 670),
        p("payment and provide for your...", 1020, 673, 1231, 690),
    )

    /** bm-00-29-19-500: ikinci bildirim. */
    private val buck2 = listOf(
        p("BuckMe", 1044, 586, 1100, 601),
        p("A quick Buck, from us to you:", 1012, 614, 1240, 631),
        p("we've paid \$2,000 in interest into", 1012, 634, 1240, 650),
        p("your FAMILY SAVINGS account", 1012, 653, 1226, 670),
        p("for meeting your first goal. Each...", 1012, 673, 1241, 690),
    )

    /** bm-00-29-05-206: Lucia seçim menüsü (NinoCore'un ölçtüğü kutular) ve sağ alttaki R1 tuşu. */
    private val lucia = listOf(
        p("LUCIA", 730, 391, 768, 405),
        LiveLine("A SPLIT UP & TAKE F", LiveBox(0.55, 0.586, 0.673, 0.614)),
        LiveLine("• SLOW DOWN", LiveBox(0.55, 0.625, 0.648, 0.653)),
        LiveLine("× PULL OVER", LiveBox(0.55, 0.662, 0.645, 0.691)),
        p("R1", 1103, 664, 1125, 680),
    )

    private val hud = listOf(p("Turn Left", 33, 548, 105, 562), p("0 m", 33, 566, 60, 578))

    /** Karenin [region] kısmının gri kırpması (cihazdaki `copyRegion` gibi). */
    private fun crop(name: String, region: LiveRegion): LumaPlane {
        val full = RealFrames.luma("gta6-$name.jpg")
        val r = FrameTrace.crop(region.clamped(), full.width, full.height)!!
        val out = ByteArray(r.width * r.height)
        for (y in 0 until r.height) System.arraycopy(full.data, (r.top + y) * full.rowStride + r.left, out, y * r.width, r.width)
        return LumaPlane(out, r.width, r.height)
    }

    /** Okunan bölgede kalan satırlar (alt kenarı bölgenin içinde). */
    private fun inside(lines: List<LiveLine>, r: LiveRegion) = lines.filter { l -> l.box!!.top >= r.top && l.box.bottom <= r.bottom && l.box.left >= r.left }

    private class Translator(val known: Map<String, String> = emptyMap()) {
        val asked = ArrayList<String>()
        val fn: suspend (List<String>) -> List<String?> = { texts -> asked += texts; texts.map { known[it] ?: "TR $it" } }
    }

    private val band = GameNotices.BAND_REGION
    private val wide = MapCards.READ_REGION

    @Test fun noPhoneInTheNotificationFrames() {
        for (n in listOf("bm-00-29-05-206", "bm-00-29-13-394", "bm-00-29-15-457", "bm-00-29-19-500", "liquor-14-18-08")) {
            assertNull(n, PhoneLocator.find(RealFrames.rgb("gta6-$n.jpg")))
        }
    }

    /**
     * BuckMe uygulama bildirimi mesaj kartı olarak okunur (adında iki büyük harf olduğundan atılıyordu); ad çevrilmez,
     * aynı kart sahne değişse de yeniden çevrilmez, ikinci bildirim birincinin yerine geçer.
     */
    @Test fun buckMeNotificationIsAMessageCard() = runBlocking {
        val board = ScreenItemBoard(); val tr = Translator()
        val n = GameNotices(board, tr.fn, turkish = true)
        val plan = listOf(13_394L to "bm-00-29-13-394", 14_394L to "bm-00-29-13-394", 15_457L to "bm-00-29-15-457",
            16_457L to "bm-00-29-15-457", 17_457L to "bm-00-29-15-457", 19_500L to "bm-00-29-19-500", 20_500L to "bm-00-29-19-500")
        for ((t, name) in plan) {
            val lines = if (name.endsWith("19-500")) buck2 else buck1
            n.band(inside(lines, band), crop(name, band), band, t)
            val item = board.list().singleOrNull()
            if (t >= 14_394) assertTrue("$t: ${board.list()}", (item?.get("text") as? String)?.startsWith("BuckMe: TR ") == true)
        }
        assertEquals(tr.asked.toString(), 2, tr.asked.size)
        assertTrue(tr.asked[0], tr.asked[0].startsWith("Your new FAMILY SAVINGS goal is \$100,000."))
        assertTrue(tr.asked[1], tr.asked[1].startsWith("A quick Buck, from us to you:"))
        val item = board.list().single()
        assertTrue(item["text"] as String, (item["text"] as String).startsWith("BuckMe: TR A quick Buck"))
        assertEquals(GameElement.MESSAGE_CARD, item[GameElement.KIND])
        @Suppress("UNCHECKED_CAST") val box = item["box"] as Map<String, Double>
        assertTrue("kartın üstünde", box.getValue("bottom") < 586 / 720.0)
    }

    /** Kart bir okumada kaçırılsa da (sahne değişti ama kart aynı) durur; kart gidince 3 kaçırma + 4 sn sonra kalkar. */
    @Test fun messageCardFollowsTheSharedHysteresis() = runBlocking {
        val board = ScreenItemBoard(); val n = GameNotices(board, Translator().fn, turkish = true)
        n.band(inside(buck1, band), crop("bm-00-29-13-394", band), band, 0)
        n.band(inside(buck1, band), crop("bm-00-29-13-394", band), band, 1_000)
        assertEquals(1, board.list().size)
        // OCR kartı okumadı ama kart ekranda (sahne değişti): bölgenin görüntüsü aynı, kart durur.
        for (t in 2..12) n.band(emptyList(), crop("bm-00-29-15-457", band), band, t * 1_000L)
        assertEquals(1, board.list().size)
        // Kart gitti (Lucia karesi): kaçırmalar ve süre çoktan doldu, bölge değişince ilk okumada kalkar.
        val gone = (13..20).firstOrNull { t -> n.band(inside(lucia, band), crop("bm-00-29-05-206", band), band, t * 1_000L) }
        assertEquals(13, gone)
        assertTrue(board.list().isEmpty())
    }

    /** Sağ üstteki "Map updated" harita okumasının satırlarından bulunur (köşe öğesi "top-right"). */
    @Test fun mapUpdatedNotice() = runBlocking {
        for (name in listOf("bm-00-29-13-394", "bm-00-29-15-457")) {
            val lines = inside(listOf(mapUpdated) + hud + buck1, wide)
            val notice = TopRightNotice.find(lines)!!
            assertEquals(name, "Map updated", notice.text)
            val e = TopRightNotice.element(notice.box!!, "Harita güncellendi")
            // Oyundaki yazı (1920 karede): x 0,871–0,957, y 0,255–0,290; öğe sağdaki tuş simgesini de örter.
            assertTrue(name, e.box.left <= 0.871 && e.box.right <= 0.995 && e.box.top <= 0.255 && e.box.bottom >= 0.289)
            // Sağ alttaki bildirim harita kartı sanılmaz.
            assertNull(name, MapCards.find(GameNotices.outsideCorner(lines)))
            val board = ScreenItemBoard(); val tr = Translator(mapOf("Map updated" to "Harita güncellendi"))
            assertTrue(GameNotices(board, tr.fn, turkish = true).wide(lines, crop(name, wide), wide, 0))
            assertEquals("Harita güncellendi", board.list().single()["text"])
            assertEquals(GameElement.CORNER, board.list().single()[GameElement.KIND])
        }
        assertNull(TopRightNotice.find(inside(lucia, wide)))
    }

    /**
     * Lucia seçim menüsü (ortada, x 0,55–0,67): üç satır da çevrilir (iki sözcüklüler de); çeviri yazının üstüne
     * oturur, baştaki tuş simgesi görünür kalır. Menü gidince ortak histerezisle kalkar; harita açılınca hemen.
     */
    @Test fun luciaChoiceMenu() = runBlocking {
        val board = ScreenItemBoard(); val tr = Translator()
        val n = GameNotices(board, tr.fn, turkish = true)
        assertTrue(n.wide(inside(lucia, wide), crop("bm-00-29-05-206", wide), wide, 0))
        assertEquals(setOf("SPLIT UP & TAKE", "SLOW DOWN", "PULL OVER"), tr.asked.toSet())
        val items = board.list()
        assertEquals(3, items.size)
        for (item in items) {
            @Suppress("UNCHECKED_CAST") val b = item["box"] as Map<String, Double>
            // Simge sütunu (x ≈ 0,550–0,563) açık kalır; yazı (≈ 0,571'den) örtülür.
            assertTrue("$item", b.getValue("left") > 0.560 && b.getValue("left") < 0.572)
            assertTrue("$item", (b.getValue("top") + b.getValue("bottom")) / 2 in 0.58..0.70)
            assertEquals(GameElement.HINT, item[GameElement.KIND])
        }
        assertFalse("aynı menü yeniden gönderilmez", n.wide(inside(lucia, wide), crop("bm-00-29-05-206", wide), wide, 2_000))
        assertEquals(3, tr.asked.size)
        // Seçim yapıldı (BuckMe karesi): harita okuması 2 sn'de bir; 3 kaçırma + 4 sn + görüntü değişimi.
        val gone = listOf(4_000L, 6_000L, 8_000L, 10_000L).firstOrNull { t -> n.wide(inside(buck1 + mapUpdated, wide), crop("bm-00-29-13-394", wide), wide, t) && board.list().none { it[GameElement.KIND] == GameElement.HINT } }
        assertEquals(8_000L, gone)
        // Yeniden açılan menü bilinen çevirilerle gelir; harita/menü açılınca hemen kalkar.
        n.wide(inside(lucia, wide), crop("bm-00-29-05-206", wide), wide, 12_000)
        assertEquals(3, board.list().count { it[GameElement.KIND] == GameElement.HINT })
        assertTrue(n.wide(inside(lucia, wide), crop("bm-00-29-05-206", wide), wide, 14_000, menuOpen = true))
        assertTrue(board.list().isEmpty())
        assertEquals(3, tr.asked.count { it in setOf("SPLIT UP & TAKE", "SLOW DOWN", "PULL OVER") })
    }

    /** Görev şeridindeki pembe sözcük görüntüden bulunur (`docks`); çeviride karşılığı işaretlenir. */
    @Test fun questStripAccentFromRealFrames() = runBlocking {
        val docks = LiveLine("Go to the docks", LiveBox(0.4454, 0.9339, 0.5547, 0.9561))
        val liquor = RealFrames.full("gta6-liquor-14-18-08.jpg")
        assertEquals(listOf("docks"), Accent.phrases(docks, liquor))
        assertEquals(emptyList<String>(), Accent.phrases(LiveLine("Your new FAMILY SAVINGS goal", buck1[1].box), RealFrames.full("gta6-bm-00-29-13-394.jpg")))

        // Akış: harita ekranındaki satırlar (sağ alttaki harita tuşları kart sayılmaz), şerit iki okumada kararlı.
        val board = ScreenItemBoard()
        val tr = Translator(mapOf("Go to the docks" to "Limanlara git", "docks" to "Limanlar"))
        val n = GameNotices(board, tr.fn, turkish = true)
        val lines = listOf(docks, p("2D VIEW R3", 1176, 579, 1255, 596), p("ADD MARKER", 1143, 614, 1227, 630),
            p("SET DESTINATION ×", 1116, 648, 1255, 666), p("CLOSE MENU", 1146, 683, 1255, 700), p("3 / 34", 68, 671, 122, 688))
        // Vurgu için şeridin renkli kopyası (cihazda yalnız şeridin ortası).
        val color = LiveRegion.FULL to liquor
        assertFalse(n.band(inside(lines, band), crop("liquor-14-18-08", band), band, 0, questLine = 0.895, color = color))
        assertTrue(n.band(inside(lines, band), crop("liquor-14-18-08", band), band, 1_000, questLine = 0.895, color = color))
        val item = board.list().single()
        assertEquals("⟦Limanlara⟧ git", item["text"])
        assertEquals(GameElement.QUEST_STRIP, item[GameElement.KIND])
        assertEquals(listOf("Go to the docks", "docks"), tr.asked)
        // Aynı şerit yeniden çevrilmez, yeniden gönderilmez.
        assertFalse(n.band(inside(lines, band), crop("liquor-14-18-08", band), band, 2_000, questLine = 0.895, color = color))
        assertEquals(2, tr.asked.size)
    }

    /** Arama sayacı ilerleyince (gerçek karede) iz karartılmış bölgeden alınır: yalnız sayaç değişirse aynı iz. */
    @Test fun ticklingTimerDoesNotChangeTheTrace() {
        val base = crop("bm-00-29-05-206", band)
        fun ticked(v: Int): LumaPlane {
            val d = base.data.copyOf()
            // Sayacın yeri: karede x 0,90–0,95, y 0,93–0,96 (kırpmada).
            val r = band.fromFrame(LiveBox(0.90, 0.93, 0.95, 0.96))
            for (y in (r.top * base.height).toInt() until (r.bottom * base.height).toInt())
                for (x in (r.left * base.width).toInt() until (r.right * base.width).toInt()) d[y * base.width + x] = (if ((x / 3 + v) % 2 == 0) 250 else 10).toByte()
            return LumaPlane(d, base.width, base.height)
        }
        val timer = LiveLine("Kirk 00:05", band.fromFrame(LiveBox(0.90, 0.93, 0.95, 0.96)))
        val masks = TickingClock.masks(listOf(timer))
        assertEquals(TickingClock.trace(ticked(0), masks), TickingClock.trace(ticked(1), masks))
        assertTrue(TickingClock.trace(ticked(0), emptyList()) != TickingClock.trace(ticked(1), emptyList()))
        val gate = TraceReadGate()
        assertTrue(gate.shouldRead(TickingClock.trace(ticked(0), masks), 0))
        assertFalse("yalnız sayaç ilerledi: okunmaz", gate.shouldRead(TickingClock.trace(ticked(1), masks), 1_000))
        assertTrue("en geç 3 sn'de bir yine okunur", gate.shouldRead(TickingClock.trace(ticked(0), masks), 3_500))
        assertTrue("sahne değişti: okunur", gate.shouldRead(TickingClock.trace(crop("bm-00-29-13-394", band), masks), 4_000))
    }

    /** Açık telefonun içindeki yazı (eğik telefon ekranın altına taşıyor) görev şeridi ya da arama kartı sayılmaz. */
    @Test fun textInsideTheOpenPhoneIsNotAQuestOrCall() = runBlocking {
        val phone = PhoneLocator.find(RealFrames.rgb("gta6-telefon-egik-alt.jpg"))!!.box
        val rules = Gta6SubtitleRules().apply { onPhone(phone, 0) }
        val cx = phone.midX
        val bubble = LiveLine("Meet me at the docks", LiveBox(cx - 0.06, 0.93, cx + 0.06, 0.95))
        assertTrue(bubble.box!!.midX in 0.32..0.68)
        val frame = crop("telefon-egik-alt", band)
        val loose = GameNotices(ScreenItemBoard(), Translator().fn, turkish = true)
        loose.band(listOf(bubble), frame, band, 0, questLine = 0.895)
        assertTrue("telefon bilinmezse şerit sanılır", loose.band(listOf(bubble), frame, band, 1_000, questLine = 0.895))
        val board = ScreenItemBoard(); val tr = Translator()
        val n = GameNotices(board, tr.fn, turkish = true)
        for (t in 0..3) n.band(listOf(bubble), frame, band, t * 1_000L, questLine = 0.895, phone = rules.blackout(t * 1_000L))
        assertTrue(board.list().isEmpty())
        assertTrue(tr.asked.isEmpty())
        assertTrue("sayaç kararması kapının bekleme süresinden uzun", GameNotices.TIMER_MS > TraceReadGate.MAX_REUSE_MS)
    }
}
