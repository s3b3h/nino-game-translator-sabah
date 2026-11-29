// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.link.LinkFormat
import com.ninotranslator.core.link.NinoMessage
import com.ninotranslator.core.link.ShowPayload
import com.ninotranslator.core.link.SubtitlePosition
import com.ninotranslator.core.reading.live.Frost
import com.ninotranslator.core.reading.live.LiveBox
import com.ninotranslator.core.reading.live.LiveShowKind
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.ByteBuffer
import java.util.concurrent.CopyOnWriteArrayList

/** Buzlu zemin (`show.cover`): son karenin kopyası, sıklık, gri yedek, show'a eklenmesi, 512 KB sınırı. */
class FrostShotsTest {
    /** Sahte kodlayıcı: kaç kez çağrıldığını sayar, boyutu yazar. */
    private class CountingJpeg : Frost.Jpeg {
        val calls = CopyOnWriteArrayList<Pair<Int, Int>>()
        override fun encode(pixels: IntArray, width: Int, height: Int, quality: Int): ByteArray {
            calls += width to height
            assertEquals(Frost.QUALITY, quality)
            return byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 1, 2, 3)
        }
    }

    /** NV12 kare: Y her yerde [y], renk düzlemi [u]/[v] (null ise yalnız gri). */
    private fun frame(at: Long, w: Int = 1280, h: Int = 720, y: Int = 120, uv: Pair<Int, Int>? = 90 to 200): VideoFrame {
        val luma = ByteBuffer.allocate(w * h).also { b -> repeat(w * h) { b.put(y.toByte()) }; b.flip() }
        val chroma = uv?.let { (u, v) ->
            val c = ByteBuffer.allocate(w * h / 2)
            repeat(w * h / 4) { c.put(u.toByte()); c.put(v.toByte()) }
            c.flip()
            ChromaPlanes.nv12(c, w)
        }
        return VideoFrame(luma, w, h, w, at, chroma)
    }

    @Test fun snapshotThrottledTo200ms() {
        val f = FrostShots(CountingJpeg())
        assertTrue(f.offer(frame(1_000)))
        assertFalse(f.offer(frame(1_100)))
        assertFalse(f.offer(frame(1_199)))
        assertTrue(f.offer(frame(1_200)))
        // Saat geri giderse (kaynak yeniden başladı) hemen alınır.
        assertTrue(f.offer(frame(50)))
        val s = f.last!!
        assertEquals(FrostShots.SNAP_W, s.width); assertEquals(360, s.height)
    }

    @Test fun colorAndGrayFallback() {
        val f = FrostShots(CountingJpeg())
        f.offer(frame(0))
        val p = f.last!!.rgb(10, 10)
        assertTrue("renkli", (p shr 16 and 0xFF) != (p and 0xFF))
        f.reset()
        f.offer(frame(0, uv = null))
        val g = f.last!!.rgb(10, 10)
        assertEquals(g shr 16 and 0xFF, g and 0xFF); assertEquals(g shr 8 and 0xFF, g and 0xFF)
        // Video aralığı: Y 120 → 121.
        assertEquals(121, g and 0xFF)
    }

    @Test fun coverOnlyWithSnapshot() {
        val jpeg = CountingJpeg()
        val f = FrostShots(jpeg)
        val box = LiveBox(0.1, 0.82, 0.9, 0.9)
        assertNull(f.cover(box)) // kare yok
        f.offer(frame(0))
        val c = f.cover(box)!!
        assertEquals("/9gBAgM=", c)
        // 640 genişlikteki kopyadan kesit 360'a küçülür.
        assertEquals(Frost.MAX_WIDTH, jpeg.calls.single().first)
        f.reset()
        assertNull(f.cover(box))
    }

    private fun line(id: Int, box: LiveBox?) =
        ShownLine(id, "Hold on.", "Bekle.", 2500, false, LiveShowKind.NEW, false, null, null, box, null, null, "Bekle.", emptyList())

    /** Mac `SubtitleSession.show`: kutusu olan her satırda bir cover; kutusuz satırda ve TV'ye gitmezken yok. */
    @Test fun routerAddsCoverPerShownLine() = runBlocking {
        val tv = FakeTv()
        val asked = CopyOnWriteArrayList<LiveBox>()
        val r = SubtitleRouter(CoroutineScope(Dispatchers.Unconfined), tv, { 0L }, { 0L },
            cover = { b -> asked += b; "QUJD" }) { _, _ -> }
        val box = LiveBox(0.2, 0.8, 0.8, 0.9)
        r.show(line(1, box))
        r.show(line(2, null))
        r.show(line(3, box))
        tv.subtitlesToTv = false
        r.show(line(4, box))
        assertEquals(2, asked.size)
        val shows = tv.shows
        assertEquals("QUJD", shows.first { it.id == 1 }.extras["cover"])
        assertNull(shows.first { it.id == 2 }.extras["cover"])
        assertEquals("QUJD", shows.first { it.id == 3 }.extras["cover"])
        assertNull(shows.firstOrNull { it.id == 4 }?.extras?.get("cover"))
    }

    @Test fun coverInShowJsonAndDroppedOverLimit() {
        val l = line(7, LiveBox(0.2, 0.8, 0.8, 0.9))
        val p = TvShow.payload(l, SubtitlePosition.BOTTOM, true, null, "QUJD")
        val json = NinoMessage.Show(p.copy(extras = LinkFormat.normalizeMap(p.extras))).encode()
        assertTrue(json, json.contains(""""cover":"QUJD""""))
        assertNull(TvShow.payload(l, SubtitlePosition.BOTTOM, true, null).extras["cover"])
        // Sınır: cover ile 512 KB'ı aşan show'dan yalnız cover atılır (DisplayHub her çıkıştan önce uygular).
        val big = TvShow.payload(l, SubtitlePosition.BOTTOM, true, null, "A".repeat(LinkFormat.MAX_COVER_MESSAGE_BYTES))
        val fit: ShowPayload = LinkFormat.fitShow(big)
        assertNull(fit.extras["cover"]); assertEquals("Bekle.", fit.text); assertNotNull(fit.extras["box"])
        val ok = TvShow.payload(l, SubtitlePosition.BOTTOM, true, null, "A".repeat(300_000))
        assertEquals(300_000, (LinkFormat.fitShow(ok).extras["cover"] as String).length)
    }
}
