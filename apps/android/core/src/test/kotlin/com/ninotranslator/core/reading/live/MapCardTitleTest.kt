// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.link.IconPlaceholders
import com.ninotranslator.core.link.LinkIcon
import com.ninotranslator.core.link.LegacyEventServer
import com.ninotranslator.core.translation.TermProtector
import com.ninotranslator.core.translation.Term
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Harita kartı başlığı ve emir satırı (NinoCore 5990f11, MapCardTitleTests). Satırlar gerçek GTA 6 karelerinden
 * Vision'ın okuduğu kutularla (1280 kare): `ROB VICKI'S BOSS` ve `SAVE FOR THE FUTURE` + `) OPEN BUCKME`.
 */
class MapCardTitleTest {
    private fun p(t: String, l: Double, top: Double, r: Double, b: Double) = LiveLine(t, LiveBox(l, top, r, b))

    private val robVicki = listOf(
        p("ROB VICKI'S BOSS", 0.5750, 0.4500, 0.6906, 0.4833),
        p("Vicki wants to rob her boss and split the", 0.5452, 0.4971, 0.8048, 0.5283),
        p("cash. Meet her at Delights.", 0.5453, 0.5361, 0.7187, 0.5639),
        p("RECENTER L3", 0.9031, 0.7556, 0.9781, 0.7806), p("ADD MARKER", 0.8906, 0.8526, 0.9610, 0.8780),
    )

    private val saveFuture = listOf(
        p("SAVE FOR THE FUTURE", 0.5734, 0.3583, 0.7187, 0.3889),
        p("+ Family Savings will earn interest", 0.5484, 0.4139, 0.7703, 0.4417),
        p("You are Bucked Dry. Keep adding to", 0.5453, 0.4583, 0.7844, 0.4861),
        p("your Family Savings account to reach", 0.5469, 0.4944, 0.7875, 0.5194),
        p("the next goal and earn higher interest", 0.5469, 0.5306, 0.7937, 0.5583),
        p("payments.", 0.5451, 0.5670, 0.6157, 0.5945),
        p("GOAL", 0.5453, 0.6083, 0.5734, 0.6333),
        p("\$7,000 / \$100,000 b", 0.6906, 0.6056, 0.7984, 0.6333),
        p(") OPEN BUCKME", 0.5594, 0.6750, 0.6422, 0.7000),
        p("CLOSE MENU", 0.8937, 0.9500, 0.9641, 0.9722),
    )

    @Test fun commandTitleIsImperativeAndKeepsName() {
        val card = MapCards.find(robVicki)!!
        assertEquals("ROB VICKI'S BOSS", card.title)
        assertNull(card.command)
        assertTrue(MapCards.isCommand(card.title!!))
        assertEquals("Rob Vicki's boss", MapCards.sentenceCase(card.title!!, card.sentences))
        val names = MapCards.properNames(card.title!!, card.sentences)
        assertTrue(names.toString(), "vicki" in names)
        assertEquals("VICKI'NİN PATRONUNU SOY", MapCards.upper(MapCards.dropPeriod("Vicki'nin patronunu soy."), names))
    }

    @Test fun commandLineKeepsButtonIcon() {
        val card = MapCards.find(saveFuture)!!
        assertEquals("SAVE FOR THE FUTURE", card.title)
        assertEquals("OPEN BUCKME", card.command)
        assertEquals(")", card.commandCrumb)
        assertTrue("kırıntı kutudan düşer", card.commandBox!!.left > 0.5594)
        assertFalse("Save bir emir ama kartın anahtarı değişmez", card.key.contains("buckme"))
        assertEquals("Open BuckMe", MapCards.sentenceCase(card.command!!, card.sentences))
        assertEquals("Save for the Future", MapCards.sentenceCase(card.title!!, card.sentences))
        assertEquals("BUCKME'Yİ AÇ", MapCards.upper("BuckMe'yi aç", setOf("buckme")))
        assertEquals("Family Savings faiz kazanacak. Bucked Dry seviyesindesiniz.", MapCards.fix("Family Savings faiz kazanacak. Bucked Dry'sınız."))
        assertEquals("Bucked Dry seviyesindesin.", MapCards.fix("Bucked Dry'sın."))
        // Simgenin kesilmiş görüntüsü (yazının hemen solu) gerçek kareden alınabiliyor.
        val img = IconPixels.of(RealFrames.full("gta6-save-future-01-49-54.jpg"))
        val b = card.commandBox!!
        val side = b.height * 1.3
        val glyph = LiveBox(b.left - side * 9 / 16 - 0.003, b.midY - side / 2, b.left - 0.002, b.midY + side / 2)
        assertTrue((ButtonIcons.png(img, glyph)?.size ?: Int.MAX_VALUE) <= ButtonIcons.MAX_PNG_BYTES)
        // Harf okunan simge (`A OPEN BUCKME`): kırıntı `A`.
        val a = MapCards.find(saveFuture.map { if (it.text.startsWith(")")) it.copy(text = "A OPEN BUCKME") else it })!!
        assertEquals("A", a.commandCrumb); assertEquals("OPEN BUCKME", a.command)
        // Emir olmayan büyük harfli satır emir satırı değildir.
        assertNull(MapCards.find(saveFuture.filterNot { it.text.contains("BUCKME") })!!.command)
    }

    /**
     * Kartın alt satırları (NinoCore MapCardCoverTests, findStats): `GOAL` + `$7,000 / $100,000` okunur, çevrilir ve
     * emir satırından önce gösterilir (`HEDEF: $7,000 / $100,000`); sondaki simge kırıntısı (`b`) atılır.
     */
    @Test fun goalLineIsTranslated() {
        val card = MapCards.find(saveFuture)!!
        assertEquals(listOf(MapCardStat("GOAL", "\$7,000 / \$100,000")), card.stats.map { it.copy(box = null, valueBox = null) })
        assertEquals("OPEN BUCKME", card.command)
        assertTrue("kutu alt satırları da kapsar", card.fullBox.bottom >= 0.70 && card.fullBox.right >= 0.798)
        val p = MapCards.parts(card)
        assertEquals(listOf("Goal" to null), p.stats)
        assertTrue(p.all.containsAll(listOf("Save for the Future", "Goal", "Open BuckMe")))
        val got = p.all.associateWith { s ->
            when (s) {
                "Save for the Future" -> "Gelecek için biriktir"
                "Goal" -> "Hedef"
                "Open BuckMe" -> "BuckMe'yi aç"
                else -> "TR $s"
            }
        }
        val text = MapCards.compose(card, p, got, "tr", "⟦T1⟧")!!
        val rows = text.split("\n")
        assertEquals("GELECEK İÇİN BİRİKTİR", rows[0])
        assertEquals("HEDEF: \$7,000 / \$100,000", rows[2])
        assertEquals("⟦T1⟧ BUCKME'Yİ AÇ", rows[3])
        // Alt satır çevrilemezse özgün yazı kalır; başlık ya da cümle çevrilemezse kart yok.
        assertEquals("GOAL: \$7,000 / \$100,000", MapCards.compose(card, p, got - "Goal", "tr")!!.split("\n")[2])
        assertNull(MapCards.compose(card, p, got - "Save for the Future", "tr"))
    }

    /** UNCLE JACK'S LIQUOR (NinoCore testAlternatingReadingsGiveOneCard kutuları): FEATURES, SECURITY / LOW, TAKE VALUE / $100 - $1,000. */
    @Test fun liquorCardStats() {
        val lines = listOf(
            p("RECENTER L3", 0.905, 0.755, 0.98, 0.783), p("ADD MARKER", 0.891, 0.853, 0.961, 0.878),
            p("UNCLE JACK'S LIQUOR - PORT GELLHORN", 0.545, 0.377, 0.805, 0.414),
            p("Liquor store selling beer, snacks, and", 0.547, 0.420, 0.783, 0.455), p("smokes.", 0.547, 0.465, 0.600, 0.485),
            p("322 m FEATURES", 0.484, 0.503, 0.595, 0.530), p("SECURITY", 0.545, 0.549, 0.594, 0.575),
            p("LOW", 0.778, 0.550, 0.802, 0.572), p("TAKE VALUE", 0.545, 0.597, 0.605, 0.619),
            p("\$100 - \$1,000", 0.734, 0.591, 0.798, 0.619),
        )
        val card = MapCards.find(lines)!!
        assertEquals("UNCLE JACK'S LIQUOR - PORT GELLHORN", card.title)
        assertEquals(listOf("FEATURES", "SECURITY", "TAKE VALUE"), card.stats.map { it.label })
        assertEquals(listOf(null, "LOW", "\$100 - \$1,000"), card.stats.map { it.value })
        assertNull("değerli satır (TAKE VALUE) emir değil", card.command)
        assertTrue(card.fullBox.bottom >= 0.619)
        val p = MapCards.parts(card)
        assertEquals(listOf("Features" to null, "Security" to "Low", "Take Value" to null), p.stats)
        val tr = mapOf("Liquor store selling beer, snacks, and" to "Bira, atıştırmalık ve", "smokes." to "sigara satan içki dükkânı.",
            "Features" to "Özellikler", "Security" to "Güvenlik", "Low" to "Düşük", "Take Value" to "Kazanç")
        val got = p.all.associateWith { tr[it] ?: it }
        assertEquals("UNCLE JACK'S LIQUOR - PORT GELLHORN\nBira, atıştırmalık ve sigara satan içki dükkânı.\n" +
            "ÖZELLİKLER\nGÜVENLİK: DÜŞÜK\nKAZANÇ: \$100 - \$1,000", MapCards.compose(card, p, got, "tr"))
    }

    /** NinoCore testDepositCardWithGoal: `GOAL $100 / $5,000` tek satır okunursa da kartın alt satırıdır. */
    @Test fun depositCardWithGoal() {
        val lines = listOf(
            p("Map", 0.05, 0.05, 0.10, 0.07),
            p("DEPOSIT CASH INTO BUCKME", 0.66, 0.50, 0.84, 0.52),
            p("Deposit your cash into BuckMe at one of the", 0.66, 0.53, 0.92, 0.55),
            p("nearby ATMs.", 0.66, 0.555, 0.73, 0.575),
            p("Cash is safe once it is in your", 0.66, 0.58, 0.86, 0.60),
            p("checking account at an ATM.", 0.66, 0.605, 0.83, 0.625),
            p("GOAL \$100 / \$5,000", 0.66, 0.64, 0.78, 0.66),
        )
        val card = MapCards.find(lines)!!
        assertEquals("DEPOSIT CASH INTO BUCKME", card.title)
        assertEquals(0.66, card.fullBox.bottom, 1e-9)
    }

    /** Alt satırı eksik okunan kart ayrı çevrilir; eksiksiz okunduktan sonra eksik okuma onun yerine geçmez. */
    @Test fun partialStatsDoNotReplaceFullCard() = kotlinx.coroutines.runBlocking {
        val full = MapCards.find(saveFuture)!!
        val partial = full.copy(stats = full.stats.map { it.copy(value = null) })
        val keeper = MapCardKeeper()
        val crop = LumaPlane(ByteArray(64 * 64), 64, 64)
        var calls = 0
        assertEquals("eksik", keeper.seen(partial, crop, LiveRegion.FULL) { calls++; "eksik" })
        assertEquals("tam", keeper.seen(full, crop, LiveRegion.FULL) { calls++; "tam" })
        assertEquals("tam", keeper.seen(partial, crop, LiveRegion.FULL) { calls++; "yeniden" })
        assertEquals(2, calls)
        val mem = MapCardMemory()
        mem.put(partial, "eksik"); mem.put(full, "tam")
        assertEquals("eksik", mem.get(partial)); assertEquals("tam", mem.get(full))
    }

    @Test fun upperAndCaseRules() {
        assertTrue(MapCards.isCommand("CHECK OUT THE MUD CLUB"))
        assertFalse(MapCards.isCommand("UNCLE JACK'S LIQUOR - PORT GELLHORN"))
        assertEquals("Meet Kirk", MapCards.sentenceCase("MEET KIRK", listOf("A man named Kirk.")))
        assertEquals("İSTANBUL'A GİT", MapCards.upper("istanbul'a git", emptySet()))
    }

    // ---- tuş yer tutucusu: protokol ve çeviri ----

    @Test fun placeholderHelpers() {
        assertEquals(listOf("T1", "T12"), IconPlaceholders.ids("a ⟦T1⟧ b ⟦T12⟧ ⟦Arabana⟧ ⟦3⟧"))
        assertTrue(LinkIcon.isValidId("T99")); assertFalse(LinkIcon.isValidId("T100")); assertFalse(LinkIcon.isValidId("t1"))
        val icons = listOf(LinkIcon("T1", "dpad-right"), LinkIcon("T2", png = "AAAA"))
        assertEquals("Bas [→] ya da [■]", IconPlaceholders.readable("Bas ⟦T1⟧ ya da ⟦T2⟧", icons))
        assertEquals("⟦Arabana⟧ git", IconPlaceholders.readable("⟦Arabana⟧ git ⟦T3⟧", icons))
        val many = (1..10).map { LinkIcon("T$it", "cross") }
        assertEquals(LinkIcon.MAX_COUNT, LinkIcon.encode(many)!!.size)
        assertNull(LinkIcon.encode(emptyList()))
        assertEquals(listOf(LinkIcon("T3", "circle")), LinkIcon.decode(listOf(mapOf("id" to "X1", "name" to "cross"), mapOf("id" to "T2"), mapOf("id" to "T3", "name" to "circle"))))
        // tv-web'in çizdiği adlar (text.js NAMED + L1–R3).
        assertEquals(18, LinkIcon.KNOWN_NAMES.size)
    }

    @Test fun ensurePlacesLostPlaceholder() {
        assertEquals("Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut", IconPlaceholders.ensure("Ortağınla etkileşime geçmek için tuşu basılı tut", listOf("T1"), "tr"))
        assertEquals("Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut", IconPlaceholders.ensure("Ortağınla etkileşime geçmek için basılı tut", listOf("T1"), "tr"))
        assertEquals("Kapıyı açmak için ⟦T1⟧ bas.", IconPlaceholders.ensure("Kapıyı açmak için bas.", listOf("T1"), "tr"))
        assertEquals("Haritayı aç ⟦T1⟧.", IconPlaceholders.ensure("Haritayı aç.", listOf("T1"), "tr"))
        assertEquals("⟦T1⟧ tuşunu basılı tut", IconPlaceholders.ensure("⟦T1⟧ tuşunu basılı tut", listOf("T1"), "tr"))
        assertEquals("Halte die ⟦T1⟧ gedrückt", IconPlaceholders.ensure("Halte die Taste gedrückt", listOf("T1"), "de"))
        assertEquals("⟦T1⟧ Mantén para interactuar", IconPlaceholders.ensure("Mantén para interactuar", listOf("T1"), "es"))
        // Cihaz çevirmeninin bozduğu biçimler düzelir, ikinci kez yazılmaz.
        assertEquals("Etkileşim için ⟦T1⟧ basılı tut", IconPlaceholders.ensure("Etkileşim için [T1] basılı tut", listOf("T1"), "tr"))
        assertEquals("Etkileşim için ⟦T1⟧ basılı tut", IconPlaceholders.ensure("Etkileşim için ⟦ T1 ⟧ basılı tut", listOf("T1"), "tr"))
        assertEquals("⟦T1⟧ basılı tut", IconPlaceholders.ensure("⟦T1⟧ basılı tut ⟦T1⟧ ⟦T5⟧", listOf("T1"), "tr"))
    }

    /** Terim koruma (`⟦0⟧`) tuş yer tutucusuna (`⟦T1⟧`) dokunmaz; vurgu işareti de. */
    @Test fun termShieldAndAccentKeepIconPlaceholder() {
        val tp = TermProtector(listOf(Term("Lucia", "Lucia")))
        val pr = tp.protect("Hold ⟦T1⟧ to interact with Lucia")
        assertEquals("Hold ⟦T1⟧ to interact with ⟦0⟧", pr.text)
        assertEquals("⟦T1⟧ basılı tutarak Lucia ile konuş", tp.restore("⟦T1⟧ basılı tutarak ⟦0⟧ ile konuş", pr))
        assertEquals("⟦T1⟧ ile ⟦arabana⟧ bin", Accent.mark("⟦T1⟧ ile arabana bin", "arabana"))
    }

    /** Ekran öğesi `icons` taşır (yalnız metinde kalanlar); eski 8787 öğesi okunur metin, `icons` yok. */
    @Test fun screenItemIconsAndLegacy() {
        val icons = listOf(LinkIcon("T1", "dpad-right"), LinkIcon("T2", "cross"))
        val e = QuestStrip.element(listOf(LiveLine("Hold ) to interact with your partner", LiveBox(0.3735, 0.9432, 0.625, 0.9769))),
            "Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut", icons)!!
        assertEquals(listOf(LinkIcon("T1", "dpad-right")), e.icons)
        val item = GameElement.forTv(listOf(e.item())).single()
        assertEquals(listOf(mapOf("id" to "T1", "name" to "dpad-right")), item["icons"])
        assertNull(QuestStrip.element(listOf(LiveLine("Go", LiveBox(0.4, 0.93, 0.6, 0.96))), "Git")!!.item()["icons"])
        val legacy = IconPlaceholders.legacyItem(item)
        assertEquals("Ortağınla etkileşime geçmek için [→] basılı tut", legacy["text"])
        assertFalse("icons" in legacy)
        assertEquals("[■] BUCKME'Yİ AÇ", IconPlaceholders.legacyItem(MapCards.item(LiveBox(0.5, 0.5, 0.8, 0.7), 0.03, "⟦T1⟧ BUCKME'Yİ AÇ", listOf(LinkIcon("T1", png = "iVBORw0KGgo="))))["text"])
        LegacyEventServer::class // eski sunucu aynı dönüşümü kullanır (show, screen, region)
    }
}
