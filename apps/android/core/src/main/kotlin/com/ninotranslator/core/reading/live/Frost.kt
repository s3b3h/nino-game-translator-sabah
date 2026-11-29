// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import java.util.Base64
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Buzlu zemin (`show.cover`, protokol.md): altyazı kutusunun arkasının bulanık, küçük JPEG'i. NinoCore
 * `GameReading.Frost.background` ile aynı adımlar: kutu genişletilir, kesilir, en çok 360 px genişliğe küçültülür,
 * kenarı uzatılarak Gauss bulanıklığı (yarıçap en az 8, yüksekliğin 0,55'i), parlaklık −0,12, doygunluk 1,15,
 * karşıtlık 0,9; JPEG kalitesi 0,55, base64. JPEG kodlayıcı dışarıdan verilir (Android'de Bitmap, testte ImageIO).
 */
object Frost {
    const val MAX_WIDTH = 360
    const val QUALITY = 55
    const val PAD_X = 0.04
    const val PAD_Y = 0.035

    /** JPEG kodlayıcı: 0xRRGGBB pikseller, genişlik, yükseklik, kalite (0–100). */
    fun interface Jpeg { fun encode(pixels: IntArray, width: Int, height: Int, quality: Int): ByteArray? }

    /** Kutu x'te 0,04, y'de 0,035 genişletilir; kare dışına taşmaz. */
    fun expanded(b: LiveBox): LiveBox = LiveBox(
        (b.left - PAD_X).coerceIn(0.0, 1.0), (b.top - PAD_Y).coerceIn(0.0, 1.0),
        (b.right + PAD_X).coerceIn(0.0, 1.0), (b.bottom + PAD_Y).coerceIn(0.0, 1.0),
    )

    /** Bulanık görüntü; kesit boşsa null. [frame] tam kare (küçültülmüş olabilir), [box] 0–1 oranında. */
    fun image(frame: RgbImage, box: LiveBox): RgbImage? {
        val e = expanded(box)
        val x0 = (e.left * frame.width).toInt().coerceIn(0, frame.width)
        val x1 = (e.right * frame.width).roundToInt().coerceIn(0, frame.width)
        val y0 = (e.top * frame.height).toInt().coerceIn(0, frame.height)
        val y1 = (e.bottom * frame.height).roundToInt().coerceIn(0, frame.height)
        val cw = x1 - x0; val ch = y1 - y0
        if (cw < 2 || ch < 2) return null
        val scale = min(1.0, MAX_WIDTH.toDouble() / cw)
        val w = max(1, (cw * scale).roundToInt()); val h = max(1, (ch * scale).roundToInt())
        // Küçültme: hedef pikselin kapladığı alanın ortalaması.
        val r = FloatArray(w * h); val g = FloatArray(w * h); val b = FloatArray(w * h)
        for (oy in 0 until h) {
            val sy0 = y0 + oy * ch / h; val sy1 = max(sy0 + 1, y0 + (oy + 1) * ch / h)
            for (ox in 0 until w) {
                val sx0 = x0 + ox * cw / w; val sx1 = max(sx0 + 1, x0 + (ox + 1) * cw / w)
                var sr = 0; var sg = 0; var sb = 0; var n = 0
                for (y in sy0 until sy1) for (x in sx0 until sx1) {
                    val p = frame.pixels[y * frame.width + x]
                    sr += (p shr 16) and 0xFF; sg += (p shr 8) and 0xFF; sb += p and 0xFF; n++
                }
                val i = oy * w + ox
                r[i] = sr / (255f * n); g[i] = sg / (255f * n); b[i] = sb / (255f * n)
            }
        }
        val sigma = max(8.0, ch * scale * 0.55)
        for (c in arrayOf(r, g, b)) blur(c, w, h, sigma)
        val out = RgbImage(w, h)
        for (i in 0 until w * h) {
            // CIColorControls sırası: doygunluk, parlaklık, karşıtlık (0,5 çevresinde).
            val l = 0.2125f * r[i] + 0.7154f * g[i] + 0.0721f * b[i]
            fun tone(v: Float): Int {
                val s = l + (v - l) * 1.15f
                val c = ((s - 0.12f) - 0.5f) * 0.9f + 0.5f
                return (c * 255f).roundToInt().coerceIn(0, 255)
            }
            out.pixels[i] = (tone(r[i]) shl 16) or (tone(g[i]) shl 8) or tone(b[i])
        }
        return out
    }

    /** base64 JPEG; görüntü ya da kodlama yoksa null. */
    fun background(frame: RgbImage, box: LiveBox, jpeg: Jpeg): String? {
        val img = image(frame, box) ?: return null
        val data = jpeg.encode(img.pixels, img.width, img.height, QUALITY) ?: return null
        if (data.isEmpty()) return null
        return Base64.getEncoder().encodeToString(data)
    }

    /** Üç kutu bulanıklığıyla Gauss yaklaşımı; kenar pikseli uzatılır (CI `clampedToExtent`). */
    private fun blur(c: FloatArray, w: Int, h: Int, sigma: Double) {
        val tmp = FloatArray(c.size)
        for (size in boxSizes(sigma)) {
            val rad = (size - 1) / 2
            pass(c, tmp, w, h, rad, horizontal = true)
            pass(tmp, c, w, h, rad, horizontal = false)
        }
    }

    /** Standart sapması [sigma] olan Gauss'a yakın üç kutu genişliği (tek sayılar). */
    internal fun boxSizes(sigma: Double): IntArray {
        val ideal = sqrt(12 * sigma * sigma / 3 + 1)
        var wl = ideal.toInt(); if (wl % 2 == 0) wl--
        val wu = wl + 2
        val m = ((12 * sigma * sigma - 3 * wl * wl - 12 * wl - 9) / (-4 * wl - 4)).roundToInt()
        return IntArray(3) { if (it < m) wl else wu }
    }

    private fun pass(src: FloatArray, dst: FloatArray, w: Int, h: Int, rad: Int, horizontal: Boolean) {
        val len = if (horizontal) w else h
        val lines = if (horizontal) h else w
        val norm = 1f / (2 * rad + 1)
        for (line in 0 until lines) {
            fun at(k: Int): Float { val q = k.coerceIn(0, len - 1); return if (horizontal) src[line * w + q] else src[q * w + line] }
            var acc = 0f
            for (k in -rad..rad) acc += at(k)
            for (k in 0 until len) {
                if (horizontal) dst[line * w + k] = acc * norm else dst[k * w + line] = acc * norm
                acc += at(k + rad + 1) - at(k - rad)
            }
        }
    }
}
