// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.nio.ByteBuffer

class SceneLightTest {
    private fun plane(w: Int, h: Int, v: (Int, Int) -> Int) = ByteBuffer.allocate(w * h).also { b ->
        for (y in 0 until h) for (x in 0 until w) b.put(y * w + x, v(x, y).toByte())
    }

    @Test fun medianOfRegion() {
        val full = LiveRegion(0.0, 1.0, 0.0, 1.0)
        assertEquals(0.0, SceneLight.of(plane(200, 100) { _, _ -> 16 }, 200, 100, 200, full)!!, 1e-9)
        assertEquals(1.0, SceneLight.of(plane(200, 100) { _, _ -> 235 }, 200, 100, 200, full)!!, 1e-9)
        // Alt yarı beyaz, üst yarı siyah: yalnız alt bölge okunur.
        val split = plane(200, 100) { _, y -> if (y >= 50) 235 else 16 }
        assertEquals(1.0, SceneLight.of(split, 200, 100, 200, LiveRegion(0.5, 1.0, 0.0, 1.0))!!, 1e-9)
        assertEquals(0.5, SceneLight.of(plane(200, 100) { _, _ -> 128 }, 200, 100, 200, full, videoRange = false)!!, 0.01)
        assertNull(SceneLight.of(plane(10, 10) { _, _ -> 0 }, 10, 10, 10, LiveRegion(0.5, 0.55, 0.5, 0.55)))
    }
}
