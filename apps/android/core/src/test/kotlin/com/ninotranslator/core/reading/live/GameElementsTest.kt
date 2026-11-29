// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Mesaj/arama kartı, görev şeridi, sağ üst bildirim ve seçim menüsü kuralları (NinoCore GameReadingElementsTests,
 * GTA6NotificationTests, PhoneFlowTests.testCallPresenter, GameReadingVisionHangTests.testTickingClock…,
 * MapCardCoverTests.testAccentMarking ve Mac SessionOverlaysTests.testQuestStripCoversOriginal vakaları).
 */
class GameElementsTest {
    private fun line(t: String, l: Double, top: Double, r: Double, b: Double) = LiveLine(t, LiveBox(l, top, r, b))

    /** NinoCore `card(name, body)`: ad ve gövde satırları sağ altta alt alta. */
    private fun card(name: String, body: List<String>, left: Double = 0.7, top: Double = 0.75) =
        listOf(line(name, left, top, left + 0.2, top + 0.03)) +
            body.mapIndexed { i, t -> line(t, left, top + 0.035 + 0.035 * i, left + 0.25, top + 0.065 + 0.035 * i) }

    // ---- kartlar (§14) ----

    @Test fun cardRecognition() {
        assertEquals("Donnie", GameCards.card(card("Donnie", listOf("See you at the pier tonight.")))?.name)
        assertNull(GameCards.card(card("TOMAS: Move.", listOf("Quick, before the guards turn."))))
        assertNull(GameCards.card(card("Okay.", listOf("Let's grab a drink later."))))
        assertNull(GameCards.card(listOf(line("Lucia", 0.7, 0.8, 0.8, 0.83))))
        assertNotNull(GameCards.card(card("Chuck's Gun Shop", listOf("Your order is ready for pickup."))))
        assertNotNull(GameCards.card(card("Brian", listOf("Thanks!"))))
        assertNull(GameCards.card(card("Brian", listOf("Thanks!"), left = 0.3)))
        assertTrue(GameCards.isList(card("Donnie", listOf("Hey what's up...", "Brian", "See you there..."))))
        assertEquals(listOf("Donnie", "See you at the pier."), GameCards.tidy(card("✓✓ Donnie", listOf("See you at the pier.", "→ Cal"))).map { it.text })
    }

    /** Uygulama bildirimi adı (`BuckMe`, 23 Kasım 00:29): adda iki büyük harf olduğundan kart sayılmıyordu. */
    @Test fun appNameRule() {
        assertTrue(GameCards.isAppName("BuckMe"))
        assertTrue(GameCards.isAppName("LifeInvader"))
        assertFalse(GameCards.isAppName("BUCKME"))
        assertFalse("tek büyük harfli ad isName'in işi", GameCards.isAppName("Jason"))
        assertFalse(GameCards.isAppName("Your new"))
        assertFalse(GameCards.isAppName("ABCDe"))
        assertEquals("BuckMe", GameCards.card(card("BuckMe", listOf("Your new FAMILY SAVINGS goal", "is \$100,000.")))?.name)
    }

    @Test fun callCards() {
        assertEquals(GameCards.CallState.CALLING, GameCards.call(card("Harbor Cabs", listOf("Calling...")))?.state)
        assertEquals(GameCards.CallState.INCOMING, GameCards.call(card("Harbor Cabs", listOf("Incoming call")))?.state)
        assertEquals(GameCards.CallState.ENDED, GameCards.call(card("Harbor Cabs", listOf("Call ended.")))?.state)
        assertEquals(GameCards.CallState.TALKING, GameCards.call(card("Harbor Cabs", listOf("00:05")))?.state)
        assertNull(GameCards.call(card("Harbor Cabs", listOf("We should split the reward now."))))
        val calling = GameCards.call(card("Harbor Cabs", listOf("Calling")))!!
        val el = GameCards.layout(calling, calling.state.turkish)!!
        assertEquals("Harbor Cabs aranıyor…", el.text)
        assertTrue(el.italic)
        assertNull(GameCards.layout(GameCards.call(card("Harbor Cabs", listOf("00:05")))!!, ""))
        // Tek satır okunan sayaç ("Kirk 00:05") da konuşmadır; altyazıdaki saat değildir.
        val kirk = GameCards.call(listOf(line("Kirk 00:05", 0.88, 0.91, 0.93, 0.93)))!!
        assertEquals("Kirk", kirk.name)
        assertEquals(GameCards.CallState.TALKING, kirk.state)
        assertNull(GameCards.call(listOf(line("Meet me at 10:30", 0.3, 0.8, 0.7, 0.83))))
    }

    /** NinoCore PhoneFlowTests.testCallPresenter: "Ad aranıyor…" kartın üstünde; konuşma başlayınca kalkar. */
    @Test fun callWatcher() {
        val w = CallWatcher()
        val lines = listOf(line("Harbor Cabs", 0.70, 0.78, 0.82, 0.80), line("Calling...", 0.70, 0.81, 0.78, 0.83))
        val call = GameCards.call(lines)!!
        val s = w.observe(call) { it.turkish } as CallWatcher.Step.Show
        assertEquals("Harbor Cabs aranıyor…", s.element.text)
        assertTrue(s.element.italic)
        assertTrue(s.element.box.bottom < 0.78)
        assertEquals(CallWatcher.Step.Missing, w.observe(null) { it.turkish })
        val talk = GameCards.call(listOf(lines[0], line("00:05", 0.70, 0.81, 0.74, 0.83)))!!
        assertEquals("konuşma sürüyor: gösterilmez", CallWatcher.Step.Drop, w.observe(talk) { it.turkish })
        // Başka dilde durum yazısı henüz çevrilmediyse bekler.
        assertEquals(CallWatcher.Step.Wait, w.observe(call) { null })
    }

    /** NinoCore testCardPresenter: iki aynı okumada çevrilir; telefon açıkken kart kalkar. */
    @Test fun messageCardWatcher() {
        val w = MessageCardWatcher()
        val c = GameCards.card(card("Donnie", listOf("b Bucked You \$50 for the job.")))!!
        assertEquals(MessageCardWatcher.Step.Wait, w.observe(c, phoneActive = false))
        val t = w.observe(c, phoneActive = false) as MessageCardWatcher.Step.Translate
        assertEquals("Bucked You \$50 for the job.", t.text)
        assertEquals("çeviri sürerken yeniden sorulmaz", MessageCardWatcher.Step.Wait, w.observe(c, phoneActive = false))
        val e = w.translated(c, t.key, "İş için 50 $ yolladım.")!!
        assertEquals("#eef0f5", e.fill)
        assertTrue(e.text.startsWith("Donnie: "))
        assertTrue(e.box.bottom < c.box!!.top)
        // Bilinen kart her kararlı okumada aynı öğeyle yeniden gösterilir (Ekranı çevir sonrası geri gelir).
        assertEquals(MessageCardWatcher.Step.Show(e), w.observe(c, phoneActive = false))
        assertEquals(MessageCardWatcher.Step.Missing, w.observe(null, phoneActive = false))
        assertEquals(MessageCardWatcher.Step.Drop, w.observe(c, phoneActive = true))
    }

    // ---- sayaç (TickingClock) ----

    @Test fun tickingClockLines() {
        assertTrue(TickingClock.isClockLine("00:05"))
        assertTrue(TickingClock.isClockLine("Kirk 00:05"))
        assertFalse(TickingClock.isClockLine("Meet me at 10:30"))
        assertFalse(TickingClock.isClockLine("I am in active pursuit of skunk ape"))
        val masks = TickingClock.masks(listOf(
            line("I am in active pursuit of skunk ape", 0.2, 0.2, 0.7, 0.35), line("00:03", 0.88, 0.6, 0.93, 0.7),
        ))
        assertEquals(1, masks.size)
        assertTrue(masks[0].left < 0.88 && masks[0].right > 0.93 && masks[0].top < 0.6 && masks[0].bottom > 0.7)
    }

    // ---- köşeler (§12) ----

    @Test fun questStripFilter() {
        val lines = listOf(line("Go to Mira's cabin", 0.38, 0.93, 0.62, 0.96), line("BRENNA: Run!", 0.4, 0.93, 0.6, 0.96),
            line("PHOTO MODE", 0.85, 0.93, 0.97, 0.96), line("Let's head back now.", 0.3, 0.93, 0.7, 0.96))
        assertEquals(listOf("Go to Mira's cabin"), QuestStrip.lines(lines, 0.9, "Let's head back now.").map { it.text })
        assertTrue("görev çizgisinin üstü şerit değil", QuestStrip.lines(listOf(line("Go to Mira's cabin", 0.38, 0.80, 0.62, 0.83)), 0.9).isEmpty())
    }

    @Test fun questStripSkipsStillTranslatingSubtitle() {
        // Gösterilen satır eskisi; yeni okunan satır henüz çevrilmedi. İkisi birlikte verilince yeni satır şerit sayılmaz.
        val lines = listOf(line("We need to get out of here fast", 0.36, 0.93, 0.64, 0.96))
        assertEquals(1, QuestStrip.lines(lines, 0.9, "Let's head back now.").size)
        assertTrue(QuestStrip.lines(lines, 0.9, "Let's head back now.\nWe need to get out of here fast").isEmpty())
    }

    /** Mac testQuestStripCoversOriginal: öğe orijinal satırın kutusunda, `plain`/`fill` yok, vurgu olduğu gibi. */
    @Test fun questStripCoversOriginal() {
        val box = LiveBox(0.4454, 0.9339, 0.5547, 0.9561)
        val e = QuestStrip.element(listOf(LiveLine("Go to the docks", box)), "⟦Limanlara⟧ git")!!
        assertEquals(box, e.box)
        val item = e.item()
        assertNull(item["plain"]); assertNull(item["fill"])
        assertEquals("⟦Limanlara⟧ git", item["text"])
        assertEquals(GameElement.QUEST_STRIP, item[GameElement.KIND])
        assertNull("tür TV'ye gitmez", GameElement.forTv(listOf(item)).single()[GameElement.KIND])
    }

    /** NinoCore testCornerTracker (kalkma ortak histerezisle; bilinen yazı her kararlı okumada yeniden verilir). */
    @Test fun stripWatcher() {
        val t = StripWatcher()
        val s = "Pull the lever to lower the bridge"
        assertEquals(StripWatcher.Step.Wait, t.observe(s, 0))
        assertEquals(StripWatcher.Step.Translate(s), t.observe(s, 1_500))
        assertEquals("çeviri sürerken yeniden sorulmaz", StripWatcher.Step.Wait, t.observe(s, 2_000))
        t.translated(s, "TR")
        assertEquals(StripWatcher.Step.Show(s, "TR"), t.observe(s, 3_000))
        assertEquals(StripWatcher.Step.Missing, t.observe(null, 4_500))
        assertEquals(StripWatcher.Step.Wait, t.observe(s, 10_500))
        assertEquals(StripWatcher.Step.Show(s, "TR"), t.observe(s, 12_000))
        // PS5'in Türkçe ekranı: 15 sn sessizlik (bildirim gibi ilk görülüşte çevrilen yazıda).
        val v = StripWatcher(stable = false, isTarget = LiveText::hasTurkishLetters)
        assertEquals(StripWatcher.Step.Wait, v.observe("Ayarları değiştir", 0))
        assertEquals(StripWatcher.Step.Wait, v.observe("Open the door", 1_000))
        assertEquals(StripWatcher.Step.Translate("Open the door"), v.observe("Open the door", 15_001))
    }

    @Test fun topRightNoticeRules() {
        assertNull("para satırı bildirim değil", TopRightNotice.find(listOf(line("\$9,335 b", 0.91, 0.12, 0.98, 0.15))))
        assertNull("harita tuşu bildirim değil", TopRightNotice.find(listOf(line("Add marker O", 0.80, 0.30, 0.95, 0.33))))
        assertNull("sol yarı değil", TopRightNotice.find(listOf(line("Map updated", 0.40, 0.25, 0.50, 0.28))))
        val n = TopRightNotice.find(listOf(line("b Map updated O", 0.85, 0.25, 0.98, 0.28)))!!
        assertEquals("Map updated", n.text)
        assertTrue("baştaki simge kırıntısı kutudan düşer", n.box!!.left > 0.86)
        val e = TopRightNotice.element(n.box!!, "Harita güncellendi")
        assertEquals("top-right", e.id); assertEquals(GameElement.CORNER, e.kind); assertEquals("#1c1c24", e.fill)
    }

    /** NinoCore testChoiceRowRules. */
    @Test fun choiceRowRules() {
        val rows = ChoiceMenu.rows(listOf(
            line("A SPLIT UP & TAKE F", 0.55, 0.586, 0.673, 0.614),
            line("• SLOW DOWN", 0.55, 0.625, 0.648, 0.653),
            line("× PULL OVER", 0.55, 0.662, 0.645, 0.691),
        ))
        assertEquals(listOf("SPLIT UP & TAKE", "SLOW DOWN", "PULL OVER"), rows.map { it.text })
        assertEquals("tek satır menü değildir", 0, ChoiceMenu.rows(listOf(line("• SLOW DOWN", 0.55, 0.625, 0.648, 0.653))).size)
        // Simgesiz okunan seçim menüsü (ML Kit simgeyi okumadı) satır düzeninden tanınır; LUCIA başlığı katılmaz.
        val bare = ChoiceMenu.rows(listOf(
            line("LUCIA", 0.570, 0.543, 0.600, 0.5625),
            line("SPLIT UP & TAKE F", 0.571, 0.586, 0.673, 0.614),
            line("SLOW DOWN", 0.571, 0.625, 0.648, 0.653), line("PULL OVER", 0.571, 0.662, 0.645, 0.691),
        ))
        assertEquals(listOf("SPLIT UP & TAKE", "SLOW DOWN", "PULL OVER"), bare.map { it.text })
        assertEquals("simge yok: kutu yazının kendisi", 0.571, bare[1].box!!.left, 1e-9)
        assertEquals("simgesiz iki satır da menüdür", 2, ChoiceMenu.rows(listOf(
            line("SLOW DOWN", 0.55, 0.625, 0.648, 0.653), line("PULL OVER", 0.55, 0.662, 0.645, 0.691),
        )).size)
        assertEquals(ChoiceMenu.key("Hold R1 to show the list"), ChoiceMenu.key("Hold (R1) to show the list"))
        assertNull("yalnız gezinme sözcükleri gösterilmez", ChoiceMenu.element(rows[0], "Back"))
    }

    /** Simgesiz kuralın yanlış pozitifleri: harita tuşları, duraklatma menüsü, altyazı, görev şeridi, uzun liste. */
    @Test fun bareChoiceMenuFalsePositives() {
        // Harita ekranının sağ alt tuşları (gerçek kare, Vision kutuları).
        assertEquals(0, ChoiceMenu.rows(listOf(line("RECENTER L3", 0.9031, 0.7556, 0.9781, 0.7806), line("2D VIEW R3", 0.9156, 0.8053, 0.9782, 0.8308),
            line("ADD MARKER", 0.8906, 0.8526, 0.9610, 0.8780), line("SET DESTINATION x", 0.8687, 0.9000, 0.9781, 0.9250))).size)
        // Duraklatma menüsü (pause-menu-17-38): sağ üstte CHAPTER 2 / SLAM DUNK, sağda karışık harfli seçenekler.
        assertEquals(0, ChoiceMenu.rows(listOf(line("CHAPTER 2", 0.9062, 0.1246, 0.9813, 0.1504), line("SLAM DUNK", 0.9061, 0.1603, 0.9845, 0.1925),
            line("Retry Checkpoint", 0.8578, 0.2472, 0.9734, 0.2750), line("Restart Mission", 0.8734, 0.3056, 0.9734, 0.3278))).size)
        // İki satırlık büyük harfli altyazı (ortada, altta) ve görev şeridi.
        assertEquals(0, ChoiceMenu.rows(listOf(line("GET DOWN", 0.46, 0.84, 0.54, 0.87), line("RIGHT NOW", 0.46, 0.88, 0.55, 0.91))).size)
        assertEquals(0, ChoiceMenu.rows(listOf(line("GO TO THE DOCKS", 0.45, 0.934, 0.555, 0.956), line("LOSE THE COPS", 0.45, 0.962, 0.55, 0.984))).size)
        // Eşit aralıklı olmayan ve 5 satırlık liste (menü listesi) sayılmaz.
        assertEquals(0, ChoiceMenu.rows(listOf(line("SLOW DOWN", 0.55, 0.50, 0.65, 0.528), line("PULL OVER", 0.55, 0.538, 0.65, 0.566),
            line("TURN AROUND", 0.55, 0.60, 0.66, 0.628))).size)
        assertEquals(0, ChoiceMenu.rows((0 until 5).map { i -> line("OPTION ROW", 0.55, 0.40 + i * 0.038, 0.65, 0.428 + i * 0.038) }).size)
        // Simgeli menü eski kuralla (konumdan bağımsız) tanınmaya devam eder.
        assertEquals(2, ChoiceMenu.rows(listOf(line("△ SLOW DOWN", 0.10, 0.20, 0.20, 0.228), line("✕ PULL OVER", 0.10, 0.238, 0.20, 0.266))).size)
    }

    // ---- vurgu (pembe sözcük) ----

    @Test fun accentMarking() {
        assertEquals("⟦Limanlara⟧ git.", Accent.mark("Limanlara git.", "liman"))
        assertEquals("⟦Limanlara⟧ git", Accent.mark("Limanlara git", "Limanlar"))
        assertEquals("Lucia'yı ⟦motele⟧ götür", Accent.mark("Lucia'yı motele götür", "Motel"))
        assertEquals("\"⟦Rıhtıma⟧\" git", Accent.mark("\"Rıhtıma\" git", "rıhtım"))
        assertNull("karşılık yoksa vurgusuz", Accent.mark("Limanlara git", "rıhtımlar"))
        assertNull("kısa sözcük tam eşleşmeli", Accent.mark("Eve git", "ev de"))
        assertFalse(Accent.isAccent(0xFFFFFF))
        assertFalse("kırmızı vurgu sayılmaz", Accent.isAccent(0xE6281E))
        assertTrue(Accent.isAccent(0xFF5FB2))
    }

    // ---- akış: tahta, histerezis ve TV gönderimi ----

    private class Asked { val texts = ArrayList<String>() }

    private fun notices(board: ScreenItemBoard, asked: Asked, turkish: Boolean = true) =
        GameNotices(board, { texts -> asked.texts += texts; texts.map { "TR " + it } }, turkish)

    private val crop = LumaPlane(ByteArray(1178 * 216) { 40 }, 1178, 216)

    /** Arama sayacı ilerledikçe ("Kirk 00:05" → "00:06") yeni okuma, çeviri ya da TV gönderimi olmaz. */
    @Test fun callTimerTicksChangeNothing() = runBlocking {
        val board = ScreenItemBoard(); val asked = Asked(); val n = notices(board, asked)
        val refresh = ScreenRefresh()
        var sends = 0
        fun send(now: Long) { if (refresh.set(board.list(), now) is ScreenRefresh.Action.Send) sends++ }
        val r = GameNotices.BAND_REGION
        for (sec in 5..15) {
            val now = sec * 1_000L
            for (lines in listOf(listOf(line("Kirk 00:%02d".format(sec), 0.88, 0.91, 0.93, 0.93)),
                    listOf(line("Kirk", 0.88, 0.88, 0.92, 0.90), line("00:%02d".format(sec), 0.88, 0.91, 0.91, 0.93)))) {
                n.band(lines, crop, r, now)
                send(now)
            }
        }
        assertTrue(asked.texts.isEmpty())
        assertEquals(0, sends)
        assertTrue(board.list().isEmpty())
        assertNotNull("sayaç ana okumada karartılır", n.timerBox(15_000))
        assertNull(n.timerBox(30_000))
        // Sayaç izden karartılır: yalnız sayaç değişince kapı yeniden okutmaz.
        assertEquals(1, n.clockMasks.size)
    }

    /** "Aranıyor" yazısı aynı kaldıkça TV'ye bir kez gider; başka dilde durum bir kez çevrilir. */
    @Test fun callingIsSentOnceAndTranslatedOnceInOtherLanguages() = runBlocking {
        val board = ScreenItemBoard(); val asked = Asked(); val n = notices(board, asked, turkish = false)
        val refresh = ScreenRefresh()
        var sends = 0
        for (t in 0..5) {
            val now = t * 1_000L
            val jitter = t * 0.001
            n.band(listOf(line("Harbor Cabs", 0.70 + jitter, 0.78, 0.82, 0.80), line("Calling...", 0.70, 0.81, 0.78, 0.83)), crop, GameNotices.BAND_REGION, now)
            if (refresh.set(board.list(), now) is ScreenRefresh.Action.Send) sends++
        }
        assertEquals(listOf("Calling…"), asked.texts)
        assertEquals(1, sends)
        assertEquals("Harbor Cabs TR Calling…", board.list().single()["text"])
        assertEquals(GameElement.CALL_CARD, board.list().single()[GameElement.KIND])
    }

    /** Tek kaçırılan okuma kartı silmez; görüntü aynı kaldıkça kart durur (ortak histerezis). */
    @Test fun missedReadingKeepsTheCardWhileTheRegionLooksTheSame() = runBlocking {
        val board = ScreenItemBoard(); val asked = Asked(); val n = notices(board, asked)
        val lines = card("Donnie", listOf("See you at the pier tonight."), left = 0.75, top = 0.80)
        n.band(lines, crop, GameNotices.BAND_REGION, 0)
        assertTrue(n.band(lines, crop, GameNotices.BAND_REGION, 1_000))
        assertEquals("Donnie: TR See you at the pier tonight.", board.list().single()["text"])
        for (t in 2..12) assertFalse(n.band(emptyList(), crop, GameNotices.BAND_REGION, t * 1_000L))
        assertEquals(1, board.list().size)
        assertEquals(listOf("See you at the pier tonight."), asked.texts)
    }
}
