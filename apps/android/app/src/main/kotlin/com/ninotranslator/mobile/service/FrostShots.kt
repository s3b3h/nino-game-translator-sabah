// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.reading.live.Frost
import com.ninotranslator.core.reading.live.LiveBox
import com.ninotranslator.core.reading.live.RgbImage
import java.io.ByteArrayOutputStream

/**
 * Buzlu zemin için son karenin küçük renkli kopyası. Kare yalnız çağrı süresince geçerli olduğundan en çok
 * [everyMs]'de bir [SNAP_W] genişliğe küçültülüp saklanır (Mac son kareyi tutar). Kaynak renk vermiyorsa gri.
 * [cover] her gösterilen satırda, kutusu biliniyorsa çağrılır (Mac `SubtitleSession.show`).
 */
class FrostShots(private val jpeg: Frost.Jpeg, private val everyMs: Long = 200) {
    @Volatile private var shot: RgbImage? = null
    @Volatile private var shotAt = Long.MIN_VALUE / 2

    /** Saklanan kopya (testler için). */
    val last: RgbImage? get() = shot

    /** Kare geldikçe çağrılır; kopya alındıysa true. */
    fun offer(frame: VideoFrame): Boolean {
        val at = frame.timestampMs
        if (at - shotAt < everyMs && at >= shotAt) return false
        if (frame.width < 2 || frame.height < 2) return false
        shotAt = at
        shot = runCatching { snapshot(frame) }.getOrNull()
        return shot != null
    }

    /** Oturum bitince ya da TV'ye altyazı gitmezken bellek bırakılır. */
    fun reset() { shot = null; shotAt = Long.MIN_VALUE / 2 }

    fun cover(box: LiveBox): String? {
        val s = shot ?: return null
        return runCatching { Frost.background(s, box, jpeg) }.getOrNull()
    }

    companion object {
        const val SNAP_W = 640

        fun snapshot(frame: VideoFrame): RgbImage {
            val w = minOf(SNAP_W, frame.width)
            val h = maxOf(1, (frame.height.toLong() * w / frame.width).toInt())
            val c = frame.chroma
            if (c != null) return RgbImage.fromYuv(frame.luma, frame.stride, frame.width, frame.height, c.u, c.v, c.rowStride, c.pixelStride, w, h)
            val out = RgbImage(w, h)
            val luma = frame.luma
            for (oy in 0 until h) {
                val y = ((oy + 0.5) * frame.height / h).toInt().coerceIn(0, frame.height - 1)
                for (ox in 0 until w) {
                    val x = ((ox + 0.5) * frame.width / w).toInt().coerceIn(0, frame.width - 1)
                    val i = y * frame.stride + x
                    val yy = if (i < luma.limit()) luma.get(i).toInt() and 0xFF else 0
                    val v = (1.164 * (yy - 16)).toInt().coerceIn(0, 255)
                    out.pixels[oy * w + ox] = (v shl 16) or (v shl 8) or v
                }
            }
            return out
        }
    }
}

/** Android JPEG kodlayıcı (Bitmap). */
object BitmapJpeg : Frost.Jpeg {
    override fun encode(pixels: IntArray, width: Int, height: Int, quality: Int): ByteArray? {
        val argb = IntArray(pixels.size) { pixels[it] or (0xFF shl 24) }
        val bmp = android.graphics.Bitmap.createBitmap(argb, width, height, android.graphics.Bitmap.Config.ARGB_8888)
        return try {
            val out = ByteArrayOutputStream()
            if (bmp.compress(android.graphics.Bitmap.CompressFormat.JPEG, quality, out)) out.toByteArray() else null
        } finally { bmp.recycle() }
    }
}
