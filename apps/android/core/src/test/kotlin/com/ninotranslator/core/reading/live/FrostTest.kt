// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.awt.image.BufferedImage
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.Base64
import javax.imageio.IIOImage
import javax.imageio.ImageIO
import javax.imageio.ImageWriteParam

/** Buzlu zemin (NinoCore `GameReading.Frost.background`): kesit, boyut, bulanıklık, biçim. */
class FrostTest {
    /** JVM JPEG kodlayıcı (Android'de Bitmap). */
    private val jpeg = Frost.Jpeg { px, w, h, q ->
        val img = BufferedImage(w, h, BufferedImage.TYPE_INT_RGB)
        img.setRGB(0, 0, w, h, px, 0, w)
        val out = ByteArrayOutputStream()
        val writer = ImageIO.getImageWritersByFormatName("jpeg").next()
        ImageIO.createImageOutputStream(out).use { s ->
            writer.output = s
            val p = writer.defaultWriteParam.apply { compressionMode = ImageWriteParam.MODE_EXPLICIT; compressionQuality = q / 100f }
            writer.write(null, IIOImage(img, null, null), p)
        }
        writer.dispose()
        out.toByteArray()
    }

    /** 1280×720 sahne: üst yarı kırmızı, alt yarı mavi, ortada beyaz yazı çizgileri. */
    private fun scene(w: Int = 1280, h: Int = 720): RgbImage {
        val img = RgbImage(w, h)
        for (y in 0 until h) for (x in 0 until w) {
            val text = y in (h * 0.84).toInt()..(h * 0.88).toInt() && (x / 6) % 2 == 0
            img.pixels[y * w + x] = when { text -> 0xFFFFFF; y < h / 2 -> 0xC02020; else -> 0x2030C0 }
        }
        return img
    }

    private val box = LiveBox(0.1, 0.82, 0.9, 0.9)

    @Test fun expandedBoxClampsToFrame() {
        val e = Frost.expanded(LiveBox(0.02, 0.01, 0.99, 0.98))
        assertEquals(LiveBox(0.0, 0.0, 1.0, 1.0), e)
        val m = Frost.expanded(box)
        assertEquals(0.06, m.left, 1e-9); assertEquals(0.785, m.top, 1e-9)
        assertEquals(0.94, m.right, 1e-9); assertEquals(0.935, m.bottom, 1e-9)
    }

    @Test fun widthCappedAt360AndAspectKept() {
        val img = Frost.image(scene(), box)!!
        assertEquals(Frost.MAX_WIDTH, img.width)
        // Kesit 0,88 × 0,15 (1126 × 108 px) → 360 × ~35.
        assertEquals(35.0, img.height.toDouble(), 1.5)
        // Küçük kesit büyütülmez.
        val small = Frost.image(scene(400, 225), LiveBox(0.4, 0.4, 0.6, 0.5))!!
        assertTrue(small.width < Frost.MAX_WIDTH)
    }

    @Test fun blurHidesTextAndToneDarkens() {
        val img = Frost.image(scene(), box)!!
        // Yazı çizgileri seçilmez: aynı satırda komşu pikseller birbirine çok yakın.
        val y = img.height / 2
        var maxStep = 0
        for (x in 1 until img.width) maxStep = maxOf(maxStep, Math.abs(img.luma(x, y) - img.luma(x - 1, y)))
        assertTrue("adım $maxStep", maxStep <= 4)
        // Parlaklık −0,12: düz beyaz kareden açık gri çıkar, beyaz değil.
        val white = RgbImage(100, 100).also { it.pixels.fill(0xFFFFFF) }
        val w = Frost.image(white, LiveBox(0.2, 0.2, 0.8, 0.8))!!
        val l = w.luma(w.width / 2, w.height / 2)
        assertTrue("aydınlık $l", l in 205..235)
    }

    @Test fun backgroundIsSmallBase64Jpeg() {
        val b64 = Frost.background(scene(), box, jpeg)!!
        val bytes = Base64.getDecoder().decode(b64)
        assertEquals(0xFF, bytes[0].toInt() and 0xFF); assertEquals(0xD8, bytes[1].toInt() and 0xFF) // JPEG SOI
        val back = ImageIO.read(ByteArrayInputStream(bytes))
        assertNotNull(back)
        assertEquals(Frost.MAX_WIDTH, back.width)
        // 360 genişlikte bulanık görüntü birkaç KB: 512 KB sınırının çok altında.
        assertTrue("boyut ${b64.length}", b64.length < 32 * 1024)
    }

    @Test fun emptyCropOrFailedEncodeGivesNull() {
        assertNull(Frost.image(scene(), LiveBox(1.2, 1.2, 1.3, 1.3))) // kare dışı: kesit boş
        assertNull(Frost.background(scene(), box) { _, _, _, _ -> null })
        assertNull(Frost.background(scene(), box) { _, _, _, _ -> ByteArray(0) })
    }

    @Test fun boxSizesApproximateSigma() {
        for (s in listOf(8.0, 19.25, 40.0)) {
            val sizes = Frost.boxSizes(s)
            assertEquals(3, sizes.size)
            assertTrue(sizes.all { it % 2 == 1 })
            // Üç kutunun varyansı toplamı σ²'ye yakın.
            val v = sizes.sumOf { (it * it - 1) / 12.0 }
            assertEquals(s * s, v, s * s * 0.15)
        }
    }
}
