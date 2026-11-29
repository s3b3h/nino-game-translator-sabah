// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.xbox

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.webrtc.EncodedImage
import org.webrtc.VideoCodecStatus
import org.webrtc.VideoDecoder

class GuardedDecoderTest {
    private class Fake(val name: String, var throwOnDecode: Throwable? = null) : VideoDecoder {
        var inits = 0
        var decodes = 0
        var released = 0
        var settings: VideoDecoder.Settings? = null
        var infos = ArrayList<VideoDecoder.DecodeInfo?>()
        override fun initDecode(settings: VideoDecoder.Settings?, callback: VideoDecoder.Callback?): VideoCodecStatus {
            inits++; this.settings = settings; return VideoCodecStatus.OK
        }
        override fun decode(image: EncodedImage?, info: VideoDecoder.DecodeInfo?): VideoCodecStatus {
            decodes++; infos += info; throwOnDecode?.let { throw it }; return VideoCodecStatus.OK
        }
        override fun release(): VideoCodecStatus { released++; return VideoCodecStatus.OK }
        override fun getImplementationName() = name
    }

    private val settings = VideoDecoder.Settings(1, 1280, 720)
    private val callback = VideoDecoder.Callback { _, _, _ -> }
    private val image: EncodedImage = EncodedImage.builder().createEncodedImage()
    private val info = VideoDecoder.DecodeInfo(false, 0)

    @Test fun exceptionFromHardwareDoesNotEscapeAndSwitchesToFallback() {
        val hw = Fake("c2.mtk.avc.decoder", NullPointerException())
        val sw = Fake("c2.android.avc.decoder")
        val reports = ArrayList<String>()
        val g = GuardedDecoder(hw, { sw }) { step, _ -> reports += step }
        assertEquals(VideoCodecStatus.OK, g.initDecode(settings, callback))
        assertEquals(VideoCodecStatus.ERROR, g.decode(image, info))
        assertEquals(listOf("decode"), reports)
        assertEquals(1, hw.released)
        assertEquals(1, sw.inits)
        assertEquals(1280, sw.settings?.width)
        assertTrue(g.onFallback)
        assertEquals("c2.android.avc.decoder", g.implementationName)
        assertEquals(VideoCodecStatus.OK, g.decode(image, info))
        assertEquals(1, hw.decodes)
    }

    @Test fun brokenFallbackStopsDecodingButNeverThrows() {
        val hw = Fake("hw", IllegalStateException("Wrong thread"))
        val sw = Fake("sw", OutOfMemoryError())
        var failures = 0
        val g = GuardedDecoder(hw, { sw }) { _, _ -> failures++ }
        g.initDecode(settings, callback)
        assertEquals(VideoCodecStatus.ERROR, g.decode(image, info))
        assertEquals(VideoCodecStatus.ERROR, g.decode(image, info))
        assertEquals(VideoCodecStatus.ERROR, g.decode(image, info))
        assertEquals(2, failures)
        assertFalse(g.onFallback)
        assertEquals(1, sw.decodes)
        assertEquals(VideoCodecStatus.OK, g.release())
    }

    // libwebrtc decode'a DecodeInfo olarak null verir (video_decoder_wrapper.cc; 4.5.4 yığınında x4 = 0).
    @Test fun nullDecodeInfoFromNativeIsAccepted() {
        val hw = Fake("hw")
        val g: VideoDecoder = GuardedDecoder(hw, { null }) { _, e -> throw AssertionError(e) }
        g.initDecode(settings, callback)
        assertEquals(VideoCodecStatus.OK, g.decode(image, null))
        assertEquals(listOf<VideoDecoder.DecodeInfo?>(null), hw.infos)
    }

    // ERROR'dan sonra libwebrtc çözücüyü bırakıp yeniden kurar: yedek çözücü bu sırada da çalışır.
    @Test fun releaseAndInitAfterErrorKeepsFallback() {
        val hw = Fake("hw", NullPointerException())
        val sw = Fake("sw")
        val g = GuardedDecoder(hw, { sw }) { _, _ -> }
        g.initDecode(settings, callback)
        assertEquals(VideoCodecStatus.ERROR, g.decode(image, null))
        assertEquals(VideoCodecStatus.OK, g.release())
        assertEquals(VideoCodecStatus.OK, g.initDecode(settings, callback))
        assertEquals(VideoCodecStatus.OK, g.decode(image, null))
        assertEquals(1, sw.released)
        assertEquals(2, sw.inits)
        assertEquals(1, sw.decodes)
        assertEquals(1, hw.decodes)
    }

    @Test fun noFallbackAvailable() {
        val hw = Fake("hw", RuntimeException())
        val g = GuardedDecoder(hw, { null }) { _, _ -> }
        g.initDecode(settings, callback)
        assertEquals(VideoCodecStatus.ERROR, g.decode(image, info))
        assertEquals(VideoCodecStatus.ERROR, g.decode(image, info))
        assertEquals(1, hw.decodes)
    }
}
