// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.link.IconPlaceholders
import com.ninotranslator.core.link.LinkIcon
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Altyazı yolunda tuş simgesi (Mac `SubtitleSession.translate`, NinoCore ButtonIconTests). Gerçek kare 23 Kasım 00:26
 * (`Hold [D-pad sağ] to interact with your partner`), cihazdaki gibi video aralığında YUV kırpmasından.
 */
class SubtitleIconsTest {
    private val frame = "gta6-hold-dpad-00-26-35.jpg"
    private val line = LiveLine("Hold ) to interact with your partner", LiveBox(0.3735, 0.9432, 0.6250, 0.9769))
    /** Altta geniş alan (satır 0,977'de bitiyor; varsayılan alt bölgenin dışında kalırdı). */
    private val region = LiveRegion(0.60, 1.0, 0.10, 0.90)

    @Test fun subtitleLineFromRealFrameGetsIcon() {
        val (exact, luma, chroma) = RealFrames.subtitleCrop(frame, region)
        for ((name, img) in listOf("renkli" to IconPixels.of(luma, exact, chroma), "gri" to IconPixels.of(luma, exact, null))) {
            val p = SubtitleIcons.prepare(line.text, SubtitleIcons.Shot(line.text, listOf(line), img))!!
            assertEquals(name, "Hold ⟦T1⟧ to interact with your partner", p.text)
            assertEquals(name, listOf(LinkIcon("T1", "dpad-right")), p.icons)
            // Çevirmen yer tutucuyu düşürse de (`tuşu`) yerine konur.
            assertEquals("Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut",
                SubtitleIcons.finish("Ortağınla etkileşime geçmek için tuşu basılı tut ", p, "tr"))
            assertEquals("Ortağınla etkileşime geçmek için [→] basılı tut",
                IconPlaceholders.readable("Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut", p.icons))
        }
        // Renk düzlemi doğru hizalı: kırpmanın bir bloğunun ortalama rengi tam karedekine yakın.
        val img = IconPixels.of(luma, exact, chroma)
        val full = RealFrames.full(frame)
        val x0 = luma.width / 4; val y0 = luma.height / 4
        val a = IntArray(3); val b = IntArray(3)
        for (y in y0 until y0 + 40) for (x in x0 until x0 + 40) {
            val fx = ((exact.left + x.toDouble() / luma.width * exact.width) * full.width).toInt()
            val fy = ((exact.top + y.toDouble() / luma.height * exact.height) * full.height).toInt()
            val p = img.rgb(x, y); val q = full.rgb(fx, fy)
            for ((k, sh) in intArrayOf(16, 8, 0).withIndex()) { a[k] += (p shr sh) and 255; b[k] += (q shr sh) and 255 }
        }
        for (k in 0..2) assertTrue("kanal $k: ${a[k] / 1600} / ${b[k] / 1600}", kotlin.math.abs(a[k] - b[k]) / 1600 <= 12)
    }

    @Test fun textButtonsAndDialogue() {
        val p = SubtitleIcons.prepare("Press L2 to aim.", null)!!
        assertEquals("Press ⟦T1⟧ to aim.", p.text)
        assertEquals(listOf(LinkIcon("T1", "L2")), p.icons)
        // Konuşan etiketli satırda (diyalog) aranmaz; simgesiz satır null (olduğu gibi çevrilir).
        assertNull(SubtitleIcons.prepare("MARA: Press L2 to aim.", null))
        assertNull(SubtitleIcons.prepare("Light the torch, kid.", null))
        // Yabancı dilde kaybolan yer tutucu satır başına.
        assertEquals("⟦T1⟧ Mik om te richten.", SubtitleIcons.finish("Mik om te richten.", p, "nl"))
        assertEquals(listOf(LinkIcon("T1", "L2")), SubtitleIcons.used("⟦T1⟧ Mik", p.icons))
        assertTrue(SubtitleIcons.used("Mik", p.icons).isEmpty())
    }

    /** Simgesiz gerçek altyazılar (GTA 6 diyalog kareleri) simge almaz. */
    @Test fun noIconsInRealDialogue() {
        val cases = listOf(
            "gta6-exit-23-41-27-618.jpg" to LiveLine("And after what we went through,", LiveBox(0.3619, 0.8861, 0.6395, 0.9176)),
            "gta6-liquor-14-18-08.jpg" to LiveLine("Go to the docks", LiveBox(0.4454, 0.9339, 0.5547, 0.9561)),
        )
        for ((name, l) in cases) {
            val (exact, luma, chroma) = RealFrames.subtitleCrop(name, region)
            assertNull(name, SubtitleIcons.prepare(l.text, SubtitleIcons.Shot(l.text, listOf(l), IconPixels.of(luma, exact, chroma))))
        }
    }

    @Test fun linesFollowTheQueueText() {
        val shot = SubtitleIcons.Shot("A\nB", listOf(LiveLine("A", LiveBox(0.3, 0.80, 0.7, 0.84)), LiveLine("B", LiveBox(0.3, 0.84, 0.7, 0.88))), null)
        assertEquals(shot.lines, SubtitleIcons.lines("A\nB", shot))
        // Sırada birleşmiş metin: kutu satır sayısına eşit bölünür.
        val merged = SubtitleIcons.lines("A one\nB two\nC three", shot)
        assertEquals(3, merged.size)
        assertEquals(0.80, merged[0].box!!.top, 1e-9); assertEquals(0.88, merged[2].box!!.bottom, 1e-9)
    }

    @Test fun edgeCrumbs() {
        assertEquals("Hold to interact", SubtitleIcons.withoutEdgeCrumbs("OC Hold to interact"))
        assertEquals("Press to jump", SubtitleIcons.withoutEdgeCrumbs("Press to jump ®"))
        assertTrue(SubtitleIcons.sameIgnoringCrumbs("OC Hold to interact with your partner", "Hold to interact with your partner"))
        assertFalse(SubtitleIcons.sameIgnoringCrumbs("Hold to interact with your partner", "Hold to interact with your partner"))
        assertFalse(SubtitleIcons.sameIgnoringCrumbs("No way. Hold to interact", "Hold to interact"))
    }

    /**
     * Tuşlu ve tuşsuz okumalar (simge okunmuyor, kırıntı ortada, kırıntı başta) aynı altyazıdır: sabitleyici + sıra
     * (okuma döngüsündeki gibi, kenar kırıntısı ekrandakiyle karşılaştırılır) tek çeviri, tek gösterim verir.
     */
    @Test fun readingsWithAndWithoutIconAreOneSubtitle() = runBlocking {
        val clock = ManualClock(10_000)
        val calls = ArrayList<String>(); val shows = ArrayList<LiveShow>()
        val q = LiveTranslationQueue(this, clock, translate = { t -> calls += t; LiveTranslation(t.reversed()) }, onShow = { shows += it })
        val st = LiveStabilizer()
        val reads = listOf(
            "Hold ) to interact with your partner", "Hold ) to interact with your partner",
            "Hold to interact with your partner", "Hold OC ) to interact with your partner",
            "OC Hold to interact with your partner", "Hold to interact with your partner OC",
            "Hold ® to interact with your partner", "Hold ) to interact with your partner",
        )
        for (r in reads) {
            clock.advance(200)
            val shown = st.shownText
            val text = if (shown != null && SubtitleIcons.sameIgnoringCrumbs(r, shown)) SubtitleIcons.withoutEdgeCrumbs(r) else r
            val reading = LiveReading.of(text)
            q.onReading(reading.text)
            when (val d = st.onReading(reading, clock.now)) {
                is LiveDecision.Translate -> q.submit(d.text, d.replacesPrevious)
                is LiveDecision.Restore -> if (!q.restore(d.text)) q.submit(d.text)
                else -> Unit
            }
            q.tick()
            repeat(5) { yield() }
        }
        assertEquals(calls.toString(), 1, calls.size)
        assertEquals(1, shows.size)
        coroutineContext.cancelChildren()
    }
}
