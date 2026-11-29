// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.translation

import com.ninotranslator.core.http.HttpTransport
import com.ninotranslator.core.reading.live.LineWrapper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Japonca hedef dil: liste, yazı denetimi, istem ve boşluksuz satır bölme. */
class JapaneseTargetTest {
    @Test fun listedAndParsed() {
        assertEquals(TargetLanguage.JA, TargetLanguage.of("ja"))
        assertEquals(TargetLanguage.JA, TargetLanguage.of("ja-JP"))
        assertTrue(TargetLanguage.JA in TargetLanguage.DEEPL_TARGETS)
        assertFalse(TargetLanguage.JA.isRightToLeft)
        assertFalse(TargetLanguage.JA.hasPacks)
        assertEquals("外に誰かいる？", TargetLanguage.JA.forDisplay("外に誰かいる？"))
    }

    @Test fun alreadyInJapanese() {
        val ja = TargetLanguage.JA
        assertTrue(ja.isAlreadyInTarget("はい"))            // hiragana
        assertTrue(ja.isAlreadyInTarget("オプション"))      // katakana
        assertTrue(ja.isAlreadyInTarget("ｵﾌﾟｼｮﾝ"))         // yarım genişlik katakana
        assertTrue(ja.isAlreadyInTarget("設定"))            // yalnız kanji
        assertTrue(ja.isAlreadyInTarget("ㇰ"))              // katakana ses uzantısı
        assertFalse(ja.isAlreadyInTarget("Press X to continue"))
        assertFalse(ja.isAlreadyInTarget("ARTHUR: 123!"))
        // Diğer diller Japonca yazıyı kendi yazısı saymaz.
        assertFalse(TargetLanguage.TR.isAlreadyInTarget("はい"))
        assertFalse(TargetLanguage.TH.isAlreadyInTarget("設定"))
    }

    @Test fun promptIsPoliteJapanese() {
        assertEquals("Japanese", AiEngine.languageName(TargetLanguage.JA))
        val p = AiEngine.systemInstruction(TargetLanguage.JA)
        assertTrue(p.contains("です/ます"))
        assertTrue(p.contains("Latin letters"))
        assertTrue(p.contains("、。！？"))
        assertTrue(p.contains("⟦T1⟧"))
    }

    @Test fun deeplSendsJa() {
        val body = DeepLEngine("k:fx", FakeHttpNone).requestBody(OnlineRequest(listOf("Hello."), TargetLanguage.JA))
        assertTrue(body, body.contains("\"target_lang\":\"JA\""))
        assertTrue(DeepLEngine("k:fx", FakeHttpNone).supports(TargetLanguage.JA))
    }

    @Test fun spacelessWrapSplitsByCharacter() {
        val text = "この扉はもう長くは持たない。今すぐここから逃げなければならないんだ、急いで！"
        assertTrue(LineWrapper.isSpaceless(text))
        val w = LineWrapper.wrap(text)
        assertTrue(w.lines.toString(), w.lines.size >= 2)
        assertEquals(text, w.lines.joinToString(""))                 // boşluk eklenmez, harf kaybolmaz
        assertTrue(w.lines.all { LineWrapper.width(it) <= LineWrapper.MAX_CHARS })
        // Satır başında kapanış işareti ya da küçük kana yok.
        for (l in w.lines.drop(1)) assertFalse(l, l.first() in "、。！？」）ーっゃゅょ")
        // Uzun satırda bile sözcük ortasında değil, en dengeli yerde bölünür; noktalamadan sonra bölme öne geçer.
        val p = LineWrapper.wrap("この扉はもう長くは持たないぞ。今すぐここから逃げなければならない！")
        assertEquals(listOf("この扉はもう長くは持たないぞ。", "今すぐここから逃げなければならない！"), p.lines)
    }

    @Test fun spacelessWrapKeepsLabelsAndLatinRuns() {
        val w = LineWrapper.wrap("ARTHUR: PS5の電源を入れてから⟦T1⟧を押して、Remote Playの画面が出るまで待ってください。")
        assertTrue(w.lines.toString(), w.lines[0].startsWith("ARTHUR: P"))
        val joined = w.lines.joinToString("\n")
        assertTrue(joined, "⟦T1⟧" in joined)
        assertFalse(joined, joined.contains("PS\n5") || joined.contains("Remote\nPlay") || joined.contains("Rem\note"))
        // Kısa Japonca satır bölünmez; genişlik tam genişlik harfi iki sayar.
        assertEquals(1, LineWrapper.wrap("外に誰かいるの？").lines.size)
        assertEquals(16, LineWrapper.width("外に誰かいるの？"))
        assertEquals(5, LineWrapper.width("Hello"))
    }

    private val FakeHttpNone = HttpTransport { throw UnsupportedOperationException() }
}
