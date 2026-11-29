// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.link.LinkFormat
import com.ninotranslator.core.link.LinkIcon
import com.ninotranslator.core.link.NinoMessage
import com.ninotranslator.core.link.SubtitlePosition
import com.ninotranslator.core.reading.live.LiveBox
import com.ninotranslator.core.reading.live.LiveShowKind
import com.ninotranslator.mobile.data.AreaPreset
import com.ninotranslator.mobile.data.TvDisplayMode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

/** Telefonun TV'ye gönderdiği `show` ve `style`, Mac (NinoMacKit SubtitleSession / DisplayLinks) ile alan alan. */
class TvShowTest {
    private fun line(text: String, source: String, tvText: String = text, icons: List<LinkIcon> = emptyList(),
                     box: LiveBox? = null, replace: Boolean = false) =
        ShownLine(7, source, text, 2500, replace, LiveShowKind.NEW, false, null, null, box, null, null, tvText, icons)

    private fun json(l: ShownLine, pos: SubtitlePosition = SubtitlePosition.BOTTOM, names: Boolean = true, light: Double? = null): String {
        val p = TvShow.payload(l, pos, names, light)
        return NinoMessage.Show(p.copy(extras = LinkFormat.normalizeMap(p.extras))).encode()
    }

    /** Mac SpeakerShowTests.testSplitRules birebir. */
    @Test fun splitRulesLikeMac() {
        assertEquals("Kapıyı tut." to "BRENNA", TvShow.splitSpeaker("BRENNA: Kapıyı tut.", "BRENNA: Hold the door.", true))
        // İki konuşan: adlar metinde kalır.
        assertEquals("A: Evet.\nB: Hayır." to null, TvShow.splitSpeaker("A: Evet.\nB: Hayır.", "ANNA: Yes.\nBO: No.", true))
        // Çeviri adla başlamıyor (paket çevirisi): bölünmez.
        assertEquals("Kapıyı tut." to null, TvShow.splitSpeaker("Kapıyı tut.", "BRENNA: Hold the door.", true))
        assertNull(TvShow.splitSpeaker("Selam.", "Hi.", true).second)
        // Ayar kapalı: ad hiç gönderilmez.
        assertNull(TvShow.splitSpeaker("BRENNA: Kapıyı tut.", "BRENNA: Hold the door.", false).second)
        // Başlık ad sayılmaz (Mac listesi).
        assertNull(TvShow.splitSpeaker("Bonus: 50 puan", "Bonus: 50 points", true).second)
        // Sağdan sola işareti gövdede kalır.
        assertEquals("‏أمسك الباب." to "BRENNA", TvShow.splitSpeaker("‏BRENNA: أمسك الباب.", "BRENNA: Hold the door.", true))
    }

    @Test fun showHasSpeakerSeparateAndNoAt() {
        assertEquals(
            """{"app":"nino","durationMs":2500,"id":7,"position":"bottom","source":"BRENNA: Hold the door.","speaker":"BRENNA","text":"Kapıyı tut.","type":"show"}""",
            json(line("BRENNA: Kapıyı tut.", "BRENNA: Hold the door.")),
        )
    }

    @Test fun allMacFields() {
        val icons = listOf(LinkIcon("T1", "cross"), LinkIcon("T2", "circle"))
        val l = line("[✕] Atla\nşimdi", "Press X to jump\nnow", tvText = "⟦T1⟧ Atla\nşimdi", icons = icons,
            box = LiveBox(0.2, 0.8, 0.8, 0.9), replace = true)
        assertEquals(
            """{"app":"nino","box":{"bottom":0.9,"left":0.2,"right":0.8,"top":0.8},"durationMs":2500,""" +
                """"icons":[{"id":"T1","name":"cross"}],"id":7,"light":0.43,"paragraphs":true,"position":"top",""" +
                """"replace":true,"source":"Press X to jump\nnow","text":"⟦T1⟧ Atla\nşimdi","type":"show"}""",
            json(l, SubtitlePosition.TOP, light = 0.4321),
        )
        // Tek satır: paragraphs yok; simgesiz: icons yok.
        val plain = json(line("Selam", "Hi"))
        assertFalse(plain.contains("paragraphs")); assertFalse(plain.contains("icons")); assertFalse(plain.contains("\"at\""))
    }

    /** Mac LiveEngine.sessionOptions: areaPreset == top || region.bottom < 0.5. */
    @Test fun positionRule() {
        assertEquals(SubtitlePosition.TOP, TvShow.position(AreaPreset.TOP, 0.9))
        assertEquals(SubtitlePosition.TOP, TvShow.position(AreaPreset.CUSTOM, 0.45))
        assertEquals(SubtitlePosition.BOTTOM, TvShow.position(AreaPreset.CUSTOM, 0.5))
        assertEquals(SubtitlePosition.BOTTOM, TvShow.position(AreaPreset.BOTTOM, 0.97))
        assertEquals(SubtitlePosition.BOTTOM, TvShow.position(AreaPreset.FULL, 1.0))
    }

    /** Mac NinoStyle(SubtitleStyle()) varsayılanı: 13 alan. */
    @Test fun styleLikeMacDefaults() {
        val m = TvStyle.mac(autoSize = true, background = 100, displayMode = TvDisplayMode.IN_APP, fontSize = 46, stackPrevious = true)
        assertEquals(
            """{"app":"nino","autoSize":true,"background":100,"backgroundShape":"fit","bold":false,"bottomPercent":7,""" +
                """"displayMode":"inApp","font":"condensed","fontSize":46,"placement":"cover","stackPrevious":true,""" +
                """"textColor":"white","theme":"classic","type":"style","watermark":true}""",
            LinkFormat.extension("style", LinkFormat.normalizeMap(m)),
        )
        // Yerleşim hep cover: 60'ın altı 100 (Mac normalize); kip ve yığma geçer.
        val o = TvStyle.mac(false, 40, TvDisplayMode.OVERLAY, 58, false)
        assertEquals(100, o["background"]); assertEquals("overlay", o["displayMode"]); assertEquals(false, o["stackPrevious"])
        assertEquals(72, TvStyle.mac(true, 72, TvDisplayMode.IN_APP, 46, true)["background"])
    }
}
