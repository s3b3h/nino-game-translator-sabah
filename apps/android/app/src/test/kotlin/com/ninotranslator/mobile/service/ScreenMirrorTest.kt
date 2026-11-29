// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.reading.live.ChoiceMenu
import com.ninotranslator.core.reading.live.GameCards
import com.ninotranslator.core.reading.live.GameElement
import com.ninotranslator.core.reading.live.LiveBox
import com.ninotranslator.core.reading.live.LiveLine
import com.ninotranslator.core.reading.live.LiveClock
import com.ninotranslator.core.reading.live.MapCards
import com.ninotranslator.core.reading.live.PhoneLayout
import com.ninotranslator.core.reading.live.PhoneMessage
import com.ninotranslator.core.reading.live.QuestStrip
import com.ninotranslator.core.reading.live.ScreenRefresh
import com.ninotranslator.core.reading.live.TopRightNotice
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Telefon tam ekranının kutuları: TV'ye giden `screen`/`region` öğelerinden aynı kaynakla. */
class ScreenMirrorTest {
    private var now = 10_000L
    private val phone = LiveBox(0.62, 0.20, 0.86, 0.90)

    private fun chatItems(title: String = "Dunk") = PhoneLayout.chat(phone, title, listOf(
        PhoneMessage("Hey", LiveBox(0.0, 0.0, 0.5, 0.1), outgoing = false) to "Selam kanka, Dunk ben.",
        PhoneMessage("Sure", LiveBox(0.5, 0.2, 1.0, 0.3), outgoing = true) to "Selam Dunk. Olur.",
        PhoneMessage("Hang in there bro!!", LiveBox(0.0, 0.4, 0.5, 0.5), outgoing = false) to "Dayan, kanka!!",
    ))

    private fun mapItems() = listOf(MapCards.item(LiveBox(0.6, 0.3, 0.95, 0.45), 0.03, "KÖPEKBALIĞI\nBalık tut. Tekneye dön."))

    @Test fun phonePanelBecomesChatBox() {
        val boxes = MirrorBoxes.fromItems(chatItems())
        val chat = boxes.single() as MirrorBox.Chat
        assertEquals("Dunk", chat.title)
        assertEquals(listOf("Selam kanka, Dunk ben.", "Selam Dunk. Olur.", "Dayan, kanka!!"), chat.bubbles.map { it.text })
        // Giden balon PhoneLayout'ta sağa yaslı: yerinden anlaşılır.
        assertEquals(listOf(false, true, false), chat.bubbles.map { it.outgoing })
    }

    @Test fun longOutgoingBubbleStaysOutgoing() {
        val long = "Tamam, yarın sabah limanda buluşalım ve tekneyi birlikte alalım."
        val items = PhoneLayout.chat(phone, "Lucia", listOf(
            PhoneMessage("a", LiveBox(0.0, 0.0, 1.0, 0.1), outgoing = true) to long,
            PhoneMessage("b", LiveBox(0.0, 0.2, 1.0, 0.3), outgoing = false) to long,
        ))
        val chat = MirrorBoxes.fromItems(items).single() as MirrorBox.Chat
        assertEquals(listOf(true, false), chat.bubbles.map { it.outgoing })
    }

    @Test fun mapCardSplitsTitleAndBody() {
        val card = MirrorBoxes.fromItems(mapItems()).single() as MirrorBox.Card
        assertEquals("KÖPEKBALIĞI", card.title)
        assertEquals(listOf("Balık tut. Tekneye dön."), card.body)
        val untitled = MirrorBoxes.fromItems(listOf(MapCards.item(LiveBox(0.6, 0.3, 0.95, 0.4), 0.03, "Yalnız açıklama."))).single() as MirrorBox.Card
        assertNull(untitled.title)
    }

    @Test fun appMessageAndCallLinesBecomeLinesBox() {
        val app = PhoneLayout.app(phone, listOf(
            PhoneMessage("Change destination", LiveBox(0.1, 0.5, 0.9, 0.55), outgoing = false, color = 0x22aa55) to "Varış yerini değiştir",
            PhoneMessage("Book Ryde", LiveBox(0.1, 0.6, 0.9, 0.65), outgoing = false) to "Ryde çağır",
        ))
        val lines = MirrorBoxes.fromItems(app).single() as MirrorBox.Lines
        assertEquals(listOf("Varış yerini değiştir", "Ryde çağır"), lines.lines)
    }

    @Test fun phoneAndMapTogetherKeepBothBoxes() {
        val boxes = MirrorBoxes.fromItems(chatItems() + mapItems())
        assertEquals(listOf(MirrorBox.Chat::class, MirrorBox.Card::class), boxes.map { it::class })
    }

    @Test fun iconPlaceholdersAndKeyTokens() {
        val text = KeyGlyphs.resolveIcons("Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut ⟦T2⟧", listOf(mapOf("id" to "T1", "name" to "dpad-right")))
        assertEquals("Ortağınla etkileşime geçmek için [→] basılı tut", text.trim())
        val parts = KeyGlyphs.split("Nişan al: L2, ateş et: [R2], zıpla ✕ ya da △")
        assertEquals(listOf("L2", "R2", "✕", "△"), parts.filter { it.key }.map { it.text })
        assertEquals("Nişan al: L2, ateş et: R2, zıpla ✕ ya da △", parts.joinToString("") { it.text })
        // Sözcük içindeki harf-rakam (ör. "GL2X") tuş sayılmaz.
        assertTrue(KeyGlyphs.split("GL2X model").none { it.key })
        // ⟦sözcük⟧ vurgusu.
        assertEquals(listOf(KeyGlyphs.Part("Jason", KeyGlyphs.Kind.HIGHLIGHT)), KeyGlyphs.split("Git: ⟦Jason⟧'ın odası").filter { it.kind == KeyGlyphs.Kind.HIGHLIGHT })
    }

    @Test fun speakerNameRule() {
        assertEquals(5, SpeakerName.length("KIRK: Skunk ape'i takip ediyorum."))
        assertEquals(14, SpeakerName.length("JASON & LUCIA: Gidelim."))
        assertEquals(0, SpeakerName.length("Kirk: küçük harfli ad değil"))
        assertEquals(0, SpeakerName.length("Saat 10:30'da gel"))
    }

    @Test fun atMostTwoNewestFirstAndRefreshKeepsOrder() {
        val book = ScreenMirrorBook { now }
        book.screen(chatItems())
        now += 2_000
        book.screen(chatItems() + mapItems())
        assertEquals(listOf(MirrorBoxes.CARD, MirrorBoxes.CHAT + "Dunk"), book.state.value.boxes.map { it.key })
        // 60 sn'lik yeniden gönderim: sıra aynı kalır.
        now += ScreenRefresh.REFRESH_MS
        book.screen(chatItems() + mapItems())
        assertEquals(listOf(MirrorBoxes.CARD, MirrorBoxes.CHAT + "Dunk"), book.state.value.boxes.map { it.key })
        // Yeni sohbet (başlık değişti) en yeni olur; en çok 2 kutu.
        now += 1_000
        book.screen(chatItems() + mapItems() + chatItems("Lucia"))
        val keys = book.state.value.boxes.map { it.key }
        assertEquals(2, keys.size)
        assertEquals(listOf(MirrorBoxes.CHAT + "Lucia", MirrorBoxes.CARD), keys)
    }

    @Test fun clearAndExpiry() {
        val book = ScreenMirrorBook { now }
        book.screen(mapItems(), 120_000)
        assertTrue(book.boxesVisible(book.state.value, now + 119_000))
        assertFalse(book.boxesVisible(book.state.value, now + 120_000))
        book.screenClear()
        assertTrue(book.state.value.boxes.isEmpty())
        // Boş liste de kutuyu kaldırır.
        book.screen(mapItems()); book.screen(emptyList())
        assertTrue(book.state.value.boxes.isEmpty())
    }

    @Test fun regionsAreThinStrips() {
        val book = ScreenMirrorBook { now }
        book.region("gorev", "Tekneye git")
        book.region("kose", "Para: 200$")
        assertEquals(listOf("Tekneye git", "Para: 200$"), book.state.value.strips.map { it.text })
        book.region("gorev", "")
        assertEquals(listOf("kose"), book.state.value.strips.map { it.id })
        book.regionClearAll()
        assertTrue(book.state.value.strips.isEmpty())
        book.region("a", "x"); book.screen(mapItems()); book.reset()
        assertEquals(MirrorState(), book.state.value)
    }

    @Test fun screenChannelMirrorsWhatGoesToTv() {
        val scope = CoroutineScope(Dispatchers.Unconfined)
        try {
            ScreenMirror.book.reset()
            val ch = ScreenChannel(scope, LiveClock { now }) { NoTvOutput() }
            ch.setOverlay(chatItems())
            assertEquals(1, ScreenMirror.state.value.boxes.size)
            // Elle "Ekranı çevir" TV listesini değiştirir: kutu kalkar, bitince geri gelir.
            ch.manual(listOf(mapOf("text" to "x")), 5_000)
            assertTrue(ScreenMirror.state.value.boxes.isEmpty())
            ch.manualClear()
            assertEquals(1, ScreenMirror.state.value.boxes.size)
            ch.setOverlay(emptyList())
            assertTrue(ScreenMirror.state.value.boxes.isEmpty())
            ch.close()
        } finally {
            ScreenMirror.book.reset(); scope.cancel()
        }
    }

    // ---- NinoCore ekran öğeleri: mesaj/arama kartı kutu, görev şeridi ve köşeler ince satır ----

    private fun gameItems(): List<Map<String, Any?>> {
        val card = GameCards.Card("BuckMe", "Your new goal is \$100,000.", LiveBox(0.79, 0.81, 0.97, 0.96), 0.023)
        val call = GameCards.Call("Harbor Cabs", GameCards.CallState.CALLING, LiveBox(0.70, 0.78, 0.82, 0.83), 0.02)
        val rows = ChoiceMenu.rows(listOf(
            LiveLine("A SPLIT UP & TAKE F", LiveBox(0.55, 0.586, 0.673, 0.614)), LiveLine("• SLOW DOWN", LiveBox(0.55, 0.625, 0.648, 0.653)),
        ))
        return listOf(
            GameCards.layout(card, "Yeni hedefin 100.000 \$.\nSür bakalım.")!!.item(),
            GameCards.layout(call, call.state.turkish)!!.item(),
            ChoiceMenu.element(rows[0], "AYRILIP AL")!!.item(), ChoiceMenu.element(rows[1], "YAVAŞLA")!!.item(),
            TopRightNotice.element(LiveBox(0.87, 0.255, 0.98, 0.283), "Harita güncellendi").item(),
            QuestStrip.element(listOf(LiveLine("Go to the docks", LiveBox(0.4454, 0.9339, 0.5547, 0.9561))), "⟦Limanlara⟧ git")!!.item(),
        )
    }

    @Test fun messageAndCallCardsAreBoxesAndCornersAreThinStrips() {
        val boxes = MirrorBoxes.fromItems(gameItems())
        assertEquals(listOf(MirrorBox.Notice(MirrorBoxes.MESSAGE, call = false, text = "BuckMe: Yeni hedefin 100.000 \$. · Sür bakalım."),
            MirrorBox.Notice(MirrorBoxes.CALL, call = true, text = "Harbor Cabs aranıyor…")), boxes)
        // Önce görev şeridi, sonra köşe, sonra seçim menüsü (satırları tek satırda).
        assertEquals(listOf("⟦Limanlara⟧ git", "Harita güncellendi", "AYRILIP AL · YAVAŞLA"), MirrorBoxes.strips(gameItems()).map { it.text })
        val book = ScreenMirrorBook { now }
        book.region("ek", "Ek alan")
        book.screen(gameItems())
        assertEquals(listOf("⟦Limanlara⟧ git", "Harita güncellendi", "AYRILIP AL · YAVAŞLA", "Ek alan"), book.state.value.strips.map { it.text })
        assertEquals(2, book.state.value.boxes.size)
        book.screenClear()
        assertEquals(listOf("Ek alan"), book.state.value.strips.map { it.text })
    }

    @Test fun itemKindNeverReachesTheTv() {
        val scope = CoroutineScope(Dispatchers.Unconfined)
        val sent = ArrayList<List<Map<String, Any?>>>()
        val tv = object : TvOutput by NoTvOutput() {
            override suspend fun screen(items: List<Map<String, Any?>>, durationMs: Int, overlay: Boolean) { sent += items }
        }
        try {
            ScreenMirror.book.reset()
            val ch = ScreenChannel(scope, LiveClock { now }) { tv }
            ch.setOverlay(gameItems())
            assertTrue(sent.single().none { GameElement.KIND in it })
            assertEquals(3, ScreenMirror.state.value.strips.size)
            ch.close()
        } finally {
            ScreenMirror.book.reset(); scope.cancel()
        }
    }
}
