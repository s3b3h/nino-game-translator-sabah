// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import java.nio.ByteBuffer

/**
 * Okunan bölgenin aydınlığı 0–1 (`show.light`; Mac `GameReading.sceneBrightness`): bölgede 19 × 9 noktalık ızgara
 * (x = 0,05·i, y = 0,1·j), parlaklıkların ortancası. Mac RGB'den hesaplar; burada Y düzlemi okunur ve video
 * aralığı (16–235) tam aralığa açılır, yani değer Mac'inkine yakındır, birebir değil.
 */
object SceneLight {
    fun of(luma: ByteBuffer, width: Int, height: Int, stride: Int, region: LiveRegion, videoRange: Boolean = true): Double? {
        val r = region.clamped()
        val x0 = r.left * width; val y0 = r.top * height
        val w = r.width * width; val h = r.height * height
        if (w < 2 || h < 2 || stride < width) return null
        val values = DoubleArray(19 * 9)
        var n = 0
        for (yi in 1..9) for (xi in 1..19) {
            val x = (x0 + xi * 0.05 * w).toInt().coerceIn(0, width - 1)
            val y = (y0 + yi * 0.1 * h).toInt().coerceIn(0, height - 1)
            val i = y * stride + x
            if (i >= luma.limit()) return null
            var v = (luma.get(i).toInt() and 0xFF).toDouble()
            if (videoRange) v = ((v - 16) * 255.0 / 219.0).coerceIn(0.0, 255.0)
            values[n++] = v
        }
        values.sort()
        val mid = n / 2
        val median = if (n % 2 == 1) values[mid] else (values[mid - 1] + values[mid]) / 2
        return median / 255
    }
}
