// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.link

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/** NinoCore (Mac) LinkSpeakerTests / LinkExtensionTests / LinkGoldenTests örnek mesajları, birebir. */
class MacShowParityTest {
    private fun encode(p: ShowPayload) = NinoMessage.Show(p.copy(extras = LinkFormat.normalizeMap(p.extras))).encode()

    @Test fun speakerIsSentSeparately() {
        assertEquals(
            """{"app":"nino","durationMs":0,"id":7,"position":"bottom","source":"BRENNA: Hold the door.","speaker":"BRENNA","text":"Kapıyı tut.","type":"show"}""",
            encode(ShowPayload(7, "Kapıyı tut.", "BRENNA: Hold the door.", extras = mapOf("speaker" to "BRENNA"))),
        )
    }

    @Test fun noSpeakerKeepsOldJson() {
        assertEquals("""{"app":"nino","durationMs":0,"id":1,"position":"bottom","text":"Selam","type":"show"}""", encode(ShowPayload(1, "Selam")))
        assertEquals(
            """{"app":"nino","durationMs":1500,"id":42,"position":"top","source":"Come here.","text":"Buraya gel.","type":"show"}""",
            encode(ShowPayload(42, "Buraya gel.", "Come here.", SubtitlePosition.TOP, 1500)),
        )
    }

    @Test fun extensionsGolden() {
        val p = ShowPayload(3, "Selam", durationMs = 2000, extras = mapOf(
            "box" to mapOf("left" to 0.1, "top" to 0.8, "right" to 0.9, "bottom" to 0.95),
            "paragraphs" to true, "replace" to true, "light" to 0.42, "cover" to "QUJD"))
        assertEquals(
            """{"app":"nino","box":{"bottom":0.95,"left":0.1,"right":0.9,"top":0.8},"cover":"QUJD","durationMs":2000,""" +
                """"id":3,"light":0.42,"paragraphs":true,"position":"bottom","replace":true,"text":"Selam","type":"show"}""",
            encode(p),
        )
        val clipped = encode(ShowPayload(1, "x", extras = mapOf("box" to mapOf("left" to -0.2, "top" to 0.123456, "right" to 1.7, "bottom" to 0.5), "light" to 0.4567)))
        assertEquals(true, clipped.contains(""""box":{"bottom":0.5,"left":0,"right":1,"top":0.1235}"""))
        assertEquals(true, clipped.contains(""""light":0.46"""))
    }

    @Test fun speakerCleaning() {
        assertEquals(null, LinkFormat.cleanSpeaker("  "))
        assertEquals(60, LinkFormat.cleanSpeaker("A".repeat(80))?.length)
        assertEquals("BRENNA: Kapıyı tut.", LinkFormat.textWithSpeaker("Kapıyı tut.", "BRENNA"))
        // Metin zaten adla başlıyorsa iki kez eklenmez.
        assertEquals("BRENNA: Kapıyı tut.", LinkFormat.textWithSpeaker("BRENNA: Kapıyı tut.", "BRENNA"))
        assertEquals("Selam", LinkFormat.textWithSpeaker("Selam", null))
    }

    @Test fun angleKeptFromPointThree() {
        assertEquals(true, Json.write(LinkFormat.normalizeMap(mapOf("angle" to 0.3))).contains("\"angle\":0.3"))
        assertFalse(Json.write(LinkFormat.normalizeMap(mapOf("angle" to 0.29))).contains("angle"))
    }

    private object Json { fun write(v: Any?) = com.ninotranslator.core.json.Json.write(v) }
}
