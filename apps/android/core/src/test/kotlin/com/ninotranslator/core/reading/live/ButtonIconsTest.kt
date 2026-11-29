// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.link.IconPlaceholders
import com.ninotranslator.core.link.LinkIcon
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Base64

/**
 * Satır içindeki kumanda tuşu simgesi (NinoCore ButtonIconTests, ed2b449 + 937d0a0). GTA 6, 23 Kasım 00:26: görev
 * şeridinde `Hold [D-pad sağ] to interact with your partner`; yazı tanıma simgeyi okumuyor (`Hold ) to …`), çeviri
 * `… tuşu basılı tut` oluyordu. Satırlar NinoCore'un (Vision) okuduğu kutularla.
 */
class ButtonIconsTest {
    private val frame = "gta6-hold-dpad-00-26-35.jpg"
    /** Vision'ın okuduğu görev şeridi satırı (1920 kare). */
    private val strip = LiveLine("Hold ) to interact with your partner", LiveBox(0.3735, 0.9432, 0.6250, 0.9769))

    @Test fun textButtonsBecomePlaceholders() {
        val p = ButtonIcons.prepare(listOf(LiveLine("Hold L2 to interact with Moses")), null)
        assertEquals("Hold ⟦T1⟧ to interact with Moses", p.text)
        assertEquals(listOf(LinkIcon("T1", "L2")), p.icons)
        val two = ButtonIcons.prepare(listOf(LiveLine("Press ✕ or (R1) to skip")), null)
        assertEquals("Press ⟦T1⟧ or ⟦T2⟧ to skip", two.text)
        assertEquals(listOf("cross", "R1"), two.icons.map { it.name })
        val none = ButtonIcons.prepare(listOf(LiveLine("Light the torch, kid.")), null)
        assertEquals("Light the torch, kid.", none.text)
        assertTrue(none.icons.isEmpty())
    }

    /** Gerçek kare, renkli kopya (1920 ve 1280) ve cihazdaki gibi YUV'dan geçmiş kare: D-pad sağ. */
    @Test fun dpadRightInQuestStrip() {
        val images = listOf(
            "1920" to IconPixels.of(RealFrames.full(frame)),
            "1280" to IconPixels.of(RealFrames.rgb(frame, 1280, 720)),
            "yuv" to IconPixels.of(RealFrames.fullViaYuv(frame)),
            "gri" to IconPixels.of(RealFrames.luma(frame), LiveRegion.FULL),
            "gri-video" to IconPixels.of(RealFrames.videoLuma(frame), LiveRegion.FULL),
        )
        for ((name, img) in images) {
            val p = ButtonIcons.prepare(listOf(strip), img)
            assertEquals(name, "Hold ⟦T1⟧ to interact with your partner", p.text)
            assertEquals(name, listOf(LinkIcon("T1", "dpad-right")), p.icons)
            for (raw in listOf("Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut", "Ortağınla etkileşime geçmek için tuşu basılı tut")) {
                assertEquals(name, "Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut", IconPlaceholders.ensure(raw, p.ids, "tr"))
            }
        }
    }

    /** Kırpılmış bölge (alt şerit okuması gibi): kutular kareye göre, sonuç aynı. */
    @Test fun regionCropGivesSameResult() {
        val full = RealFrames.luma(frame)
        val region = GameNotices.BAND_REGION
        val r = FrameTrace.crop(region, full.width, full.height)!!
        val out = ByteArray(r.width * r.height)
        for (y in 0 until r.height) System.arraycopy(full.data, (r.top + y) * full.rowStride + r.left, out, y * r.width, r.width)
        val exact = LiveRegion(r.top.toDouble() / full.height, (r.top + r.height).toDouble() / full.height,
            r.left.toDouble() / full.width, (r.left + r.width).toDouble() / full.width)
        val p = ButtonIcons.prepare(listOf(strip), IconPixels.of(LumaPlane(out, r.width, r.height), exact))
        assertEquals(listOf(LinkIcon("T1", "dpad-right")), p.icons)
    }

    /** Simgenin yeri: sözcük sırası 1, ortası x ≈ 0,42; kesilmiş görüntü ≤ 8 KB geçerli PNG. */
    @Test fun croppedIconIsSmallPng() {
        val img = IconPixels.of(RealFrames.full(frame))
        val line = LiveLine("Hold to interact with your partner", LiveBox(0.3744, 0.9448, 0.6243, 0.9754))
        val found = ButtonIcons.find(img, line)
        assertEquals(1, found.size)
        assertEquals(1, found[0].wordIndex)
        assertEquals(0.42, found[0].box.midX, 0.01)
        val png = ButtonIcons.png(img, found[0].box)!!
        assertTrue(png.size <= ButtonIcons.MAX_PNG_BYTES)
        assertEquals(listOf(0x89, 0x50, 0x4E, 0x47), png.take(4).map { it.toInt() and 0xFF })
        // JVM'in PNG okuyucusu açabiliyor (biçim doğru).
        val back = javax.imageio.ImageIO.read(png.inputStream())
        assertNotNull(back)
        assertTrue(back.width in 1..48 && back.height in 1..48)
    }

    /** Çizilmiş PS rozeti (renksiz halka, yeşil üçgen) adıyla; renksiz halka görüntü olarak gider. */
    @Test fun drawnBadge() {
        fun drawn(color: Int?): Pair<IconPixels, LiveLine> {
            val w = 1280; val h = 720
            val img = RgbImage(w, h)
            java.util.Arrays.fill(img.pixels, 0x0f0f12)
            val base = 720 - 80 - 16 // üstten
            var x = 500
            fun rect(x0: Int, y0: Int, ww: Int, hh: Int, c: Int) { for (y in y0 until y0 + hh) for (xx in x0 until x0 + ww) img.pixels[y * w + xx] = c }
            for (word in listOf(5, 2, 4)) {
                repeat(word) { rect(x, base, 9, 16, 0xffffff); x += 12 }
                x += 10
                if (word == 5) {
                    val cx = x + 15.0; val cy = base + 8.0
                    for (y in base - 10..base + 26) for (xx in x - 2..x + 32) {
                        val d = kotlin.math.hypot(xx - cx, y - cy)
                        if (d in 13.5..16.5) img.pixels[y * w + xx] = 0xd9d9d9
                    }
                    if (color != null) {
                        // İçi dolu küçük üçgen.
                        for (y in 0 until 16) for (xx in -y / 2..y / 2) img.pixels[(base + y) * w + (cx.toInt() + xx)] = color
                    }
                    x += 40
                }
            }
            val line = LiveLine("Press to jump", LiveBox(495 / 1280.0, (base - 4) / 720.0, (x + 4) / 1280.0, (base + 18) / 720.0))
            return IconPixels.of(img) to line
        }
        val (green, l1) = drawn(0x1acc4d)
        val p = ButtonIcons.prepare(listOf(l1), green)
        assertEquals("Press ⟦T1⟧ to jump", p.text)
        assertEquals("triangle", p.icons.single().name)
        val (plain, l2) = drawn(null)
        val q = ButtonIcons.prepare(listOf(l2), plain)
        assertEquals("Press ⟦T1⟧ to jump", q.text)
        val png = Base64.getDecoder().decode(q.icons.single().png)
        assertTrue(png.size <= ButtonIcons.MAX_PNG_BYTES)
    }

    /** Simgesiz satırlar (gerçek GTA 6 kareleri: diyalog, BuckMe bildirimi, Lucia menüsü başlığı) simge almaz. */
    @Test fun noIconsInPlainLines() {
        val cases = listOf(
            "gta6-exit-23-41-27-618.jpg" to LiveLine("And after what we went through,", LiveBox(0.3619, 0.8861, 0.6395, 0.9176)),
            "gta6-bm-00-29-13-394.jpg" to LiveLine("Your new FAMILY SAVINGS goal", LiveBox(1020 / 1280.0, 614 / 720.0, 1241 / 1280.0, 631 / 720.0)),
            "gta6-bm-00-29-13-394.jpg" to LiveLine("increase your next interest", LiveBox(1020 / 1280.0, 653 / 720.0, 1205 / 1280.0, 670 / 720.0)),
            "gta6-liquor-14-18-08.jpg" to LiveLine("Go to the docks", LiveBox(0.4454, 0.9339, 0.5547, 0.9561)),
        )
        for ((name, line) in cases) {
            val p = ButtonIcons.prepare(listOf(line), IconPixels.of(RealFrames.full(name)))
            assertTrue("$name: ${p.icons}", p.icons.isEmpty())
            assertEquals(line.text, p.text)
        }
    }

    /** Bölünmüş satır parçaları birleşir; simge kırıntısı (`OC`, `)`) simgenin yerine geçer. */
    @Test fun splitRowsMerge() {
        val rows = ButtonIcons.rows(listOf(LiveLine("Hold OC", LiveBox(0.37, 0.944, 0.42, 0.976)), LiveLine(") to interact with your partner", LiveBox(0.42, 0.943, 0.625, 0.977))))
        assertEquals(listOf("Hold OC ) to interact with your partner"), rows.map { it.text })
        val p = ButtonIcons.prepare(rows, IconPixels.of(RealFrames.full(frame)))
        assertEquals("Hold ⟦T1⟧ to interact with your partner", p.text)
    }
}
