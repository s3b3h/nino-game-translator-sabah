// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import org.junit.Assert.assertEquals
import org.junit.Test

class SubtitleEchoTest {
    private val sub = LiveBox(0.30, 0.88, 0.70, 0.92)
    private fun quest(text: String, box: LiveBox) = GameElement(GameElement.QUEST_STRIP, "quest", box, text, 0.03).item()

    @Test fun dropsStripItemOverTheSubtitle() {
        val echo = quest("Evet. Gösterdik onlara!", LiveBox(0.32, 0.885, 0.68, 0.915))
        val strip = quest("Kolt'lardan kurtul", LiveBox(0.43, 0.95, 0.56, 0.98))
        assertEquals(listOf(strip), SubtitleEcho.drop(listOf(echo, strip), listOf(sub), emptyList()))
    }

    @Test fun dropsItemWithTheSameTranslationElsewhere() {
        val echo = quest("Evet, gösterdik onlara!", LiveBox(0.35, 0.45, 0.65, 0.49))
        assertEquals(emptyList<Any>(), SubtitleEcho.drop(listOf(echo), emptyList(), listOf("Evet. Gösterdik onlara!")))
    }

    @Test fun keepsUnmarkedItems() {
        val phone = mapOf("text" to "Evet. Gösterdik onlara!", "box" to mapOf("left" to 0.3, "top" to 0.88, "right" to 0.7, "bottom" to 0.92))
        assertEquals(listOf(phone), SubtitleEcho.drop(listOf(phone), listOf(sub), listOf("Evet. Gösterdik onlara!")))
    }
}
