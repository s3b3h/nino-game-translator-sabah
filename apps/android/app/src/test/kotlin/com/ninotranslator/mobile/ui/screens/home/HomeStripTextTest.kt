// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import com.ninotranslator.mobile.data.Engine
import com.ninotranslator.mobile.service.CaptureCardSource
import com.ninotranslator.mobile.service.ServiceTexts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/** Ana ekranın saf kuralları; Mac'in `PlugHintTests` ve `HomeSnapshotTests` mantık vakaları. */
class HomeStripTextTest {
    private val t0 = 1_000_000_000L

    @Test fun plugHintRules() {
        val v = PlugHintVisibility(learned = false)
        assertTrue("fiş hiç kullanılmadı: hep görünür", v.isVisible(t0))
        assertNull(v.nextChange(t0))
        v.plugUsed(t0)
        assertTrue(v.learned)
        assertTrue("kullanınca 2 sn görünür", v.isVisible(t0 + 1_900))
        assertFalse(v.isVisible(t0 + 2_000))
        assertEquals(t0 + 2_000, v.nextChange(t0))

        val t1 = t0 + 10_000
        v.touchChanged(true, t1)
        assertTrue("parmak üstündeyken hep görünür", v.isVisible(t1 + 60_000))
        assertNull(v.nextChange(t1))
        v.touchChanged(false, t1 + 60_000)
        assertTrue("kalkınca 1 sn daha", v.isVisible(t1 + 60_900))
        assertFalse(v.isVisible(t1 + 61_000))

        // Uzun süre (fiş kullanımının 2 sn'si) kısa süreyle (dokunmanın 1 sn'si) kısalmaz.
        val t2 = t0 + 100_000
        v.plugUsed(t2)
        v.touchChanged(true, t2)
        v.touchChanged(false, t2 + 100)
        assertTrue(v.isVisible(t2 + 1_500))
        assertFalse(v.isVisible(t2 + 2_000))
        assertTrue(PlugHintVisibility.FADED_ALPHA <= 0.1f)
    }

    private class MemoryFlag(override var learned: Boolean = false) : PlugHintFlag

    @Test fun plugHintStateWithFakeClockAndFlag() {
        var now = t0
        val flag = MemoryFlag()
        val ui = PlugHintState(flag) { now }
        assertTrue("ilk açılış: görünür", ui.visible)
        ui.plugUsed()
        assertTrue("bayrak kalıcı", flag.learned)
        assertTrue(ui.visible)
        assertEquals(t0 + 2_000, ui.nextChangeMs)
        now = t0 + 2_100
        ui.refresh()
        assertFalse(ui.visible)
        ui.touch(true)
        assertTrue(ui.visible)
        ui.touch(false)
        now += 500; ui.refresh(); assertTrue(ui.visible)
        now += 600; ui.refresh(); assertFalse(ui.visible)
        // Sonraki açılış soluk başlar; bayrak yeri yoksa da soluk.
        assertFalse(PlugHintState(flag) { now }.visible)
        assertFalse(PlugHintState(null) { now }.visible)
    }

    @Test fun plugHintText() {
        assertEquals(PlugHintText.UNPLUG_TO_STOP, HomeStripText.plugHint(running = true, canStart = true, xbox = false))
        assertEquals(PlugHintText.PLUG_IN_TO_START, HomeStripText.plugHint(running = false, canStart = true, xbox = true))
        assertEquals(PlugHintText.CONNECT_XBOX_FIRST, HomeStripText.plugHint(running = false, canStart = false, xbox = true))
        assertEquals(PlugHintText.CONNECT_PS5_FIRST, HomeStripText.plugHint(running = false, canStart = false, xbox = false))
    }

    private val xboxKeys = listOf("xbox_error_no_account", "xbox_error_sign_in", "xbox_error_unexpected", "xbox_error_webrtc",
        "xbox_phase_busy", "xbox_phase_connecting", "xbox_phase_network", "xbox_phase_service", "xbox_phase_start_failed",
        "xbox_phase_stopped", "xbox_phase_timeout", "xbox_phase_unreachable")

    @Test fun everyReasonHasShortLabel() {
        // PS5 nedenlerinin hiçbiri genel "yeniden bağlanılıyor"a düşmez (Mac: her kopma nedeni kendi etiketine).
        for (k in ServiceTexts.PS5_REASONS) {
            assertTrue(k, HomeStripText.reasonLabel(k) !in setOf(StripLabel.RECONNECTING, StripLabel.CONNECTING))
        }
        assertEquals(StripLabel.NO_CARD, HomeStripText.reasonLabel(CaptureCardSource.KEY_NOT_FOUND))
        assertEquals(StripLabel.PERMISSION, HomeStripText.reasonLabel(CaptureCardSource.KEY_NO_PERMISSION))
        assertEquals(StripLabel.DARK_SCREEN, HomeStripText.reasonLabel(CaptureCardSource.KEY_BLACK))
        for (k in xboxKeys) assertNotNull(HomeStripText.reasonLabel(k))
        assertEquals(StripLabel.RECONNECTING, HomeStripText.reasonLabel("xbox_phase_stopped"))
        assertEquals(StripLabel.RECONNECTING, HomeStripText.reasonLabel("bilinmeyen"))
        assertEquals(StripLabel.CONNECTING, HomeStripText.reasonLabel(null))
        assertEquals(StripLabel.NOT_FOUND, HomeStripText.reasonLabel("phase_not_found_host"))
    }

    /** Kısa etiketler 13 klasörün hepsinde var ve en çok 24 harf (Mac `testShortStatusLabels`). */
    @Test fun shortLabelsExistAndAreShort() {
        val res = File("src/main/res")
        val dirs = res.listFiles().orEmpty().filter { it.name == "values" || it.name.startsWith("values-") }
            .filter { File(it, "strings.xml").exists() }
        assertTrue(dirs.size >= 13)
        for (dir in dirs) {
            val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(dir, "strings.xml"))
            val nodes = doc.getElementsByTagName("string")
            val map = HashMap<String, String>()
            for (i in 0 until nodes.length) {
                val el = nodes.item(i) as org.w3c.dom.Element
                map[el.getAttribute("name")] = el.textContent
            }
            for (label in StripLabel.entries) {
                val v = map[label.key]
                assertNotNull("${dir.name}: ${label.key}", v)
                assertTrue("${dir.name}: ${label.key} = $v", v!!.length <= 24)
            }
            val pool = map.getValue("home_translation_pool_game")
            assertFalse(dir.name, pool.contains("premium", ignoreCase = true))
        }
    }

    @Test fun sourceValue() {
        fun v(running: Boolean = false, streaming: Boolean = false, paired: Boolean = true, card: Boolean = false,
              name: String? = "PS5-123", key: String? = null) =
            HomeStripText.sourceValue(running, streaming, paired, card, name, "PS5", key)
        assertEquals(SourceValue.Ready("PS5-123"), v())
        assertEquals("ad boşsa konsolun adı", SourceValue.Ready("PS5"), v(name = " "))
        assertEquals(SourceValue.Label(StripLabel.NOT_CONNECTED), v(paired = false))
        assertEquals(SourceValue.Label(StripLabel.WAITING), v(card = true))
        assertEquals(SourceValue.Label(StripLabel.CONNECTED), v(running = true, streaming = true))
        assertEquals(SourceValue.Label(StripLabel.CONNECTING), v(running = true))
        assertEquals(SourceValue.Label(StripLabel.NOT_FOUND), v(running = true, key = "phase_not_found_host"))
        assertEquals(StripTone.WARNING, HomeStripText.sourceTone(true, false, true, "phase_asleep"))
        assertEquals(StripTone.BUSY, HomeStripText.sourceTone(true, false, true, null))
        assertEquals(StripTone.GOOD, HomeStripText.sourceTone(true, true, true, null))
        assertEquals(StripTone.IDLE, HomeStripText.sourceTone(false, false, false, null))
    }

    @Test fun tvItem() {
        assertEquals(StripLabel.TV_SET_UP, HomeStripText.tvLabel(tvSetUp = false, connectedTvs = 0))
        assertEquals(StripLabel.CONNECTED, HomeStripText.tvLabel(tvSetUp = false, connectedTvs = 1))
        assertEquals(StripLabel.WAITING, HomeStripText.tvLabel(tvSetUp = true, connectedTvs = 0))
        assertEquals(StripTone.WARNING, HomeStripText.tvTone(false, false, 0))
    }

    /** Çeviri etiketi (Mac §6.2): havuz öncelikli oyun önce, sonra kendi motor, sonra tanınan oyun, sonra "Nino". */
    @Test fun gameIdsShowReadableNames() {
        assertEquals(TranslationValue.PoolGame("GTA 6"), HomeStripText.translationValue("pool-grand-theft-auto-vi", true, "tr", Engine.FREE))
        assertEquals("GTA 6", HomeStripText.gameLabel("gta-6"))
        assertEquals("Elden Ring", HomeStripText.gameLabel("pool-elden-ring"))
        assertEquals("Mafia: The Old Country", HomeStripText.gameLabel("Mafia: The Old Country"))
        assertEquals(null, HomeStripText.gameLabel("  "))
    }

    @Test fun translationValuePrecedence() {
        assertEquals(TranslationValue.Nino, HomeStripText.translationValue(null, false, "tr", Engine.FREE))
        assertEquals(TranslationValue.PoolGame("GTA 6"), HomeStripText.translationValue("GTA 6", true, "tr", Engine.FREE))
        assertEquals("havuz öncelikli oyun önce gelir", TranslationValue.PoolGame("GTA 6"),
            HomeStripText.translationValue("GTA 6", true, "tr", Engine.DEEPL))
        assertEquals("Türkçe dışında motor önce", TranslationValue.EngineName("DeepL"),
            HomeStripText.translationValue("GTA 6", true, "ar", Engine.DEEPL))
        assertEquals(TranslationValue.EngineName("DeepL"), HomeStripText.translationValue("Other", false, "tr", Engine.DEEPL))
        assertEquals(TranslationValue.PoolGame("Other"), HomeStripText.translationValue("Other", false, "tr", Engine.FREE))
        assertEquals("ChatGPT", HomeStripText.engineName(Engine.OPENAI))
        assertNull(HomeStripText.engineName(Engine.FREE))
    }

    @Test fun updateCenter() {
        fun u(downloading: Boolean = false, version: String? = null, tv: Boolean = false, checking: Boolean = false,
              checked: Boolean = true, tvCurrent: Boolean = false) =
            HomeStripText.updateCenter(downloading, version, tv, checking, checked, tvCurrent)
        assertEquals(UpdateCenterState.Downloading("4.6.0"), u(downloading = true, version = "4.6.0"))
        assertEquals(UpdateCenterState.NewVersion("4.6.0"), u(version = "4.6.0", tv = true))
        assertEquals(UpdateCenterState.TvNew, u(tv = true))
        assertEquals(UpdateCenterState.Checking, u(checking = true))
        assertEquals(UpdateCenterState.AllUpToDate, u(tvCurrent = true))
        assertEquals(UpdateCenterState.UpToDate, u())
        assertEquals(UpdateCenterState.Check, u(checked = false))
    }

    @Test fun shortVersion() {
        assertEquals("V4.5.4", HomeStripText.shortVersion("4.5.4"))
        assertEquals("V4.5.0", HomeStripText.shortVersion("4.5.0"))
        assertEquals("V4", HomeStripText.shortVersion("4"))
        assertEquals("V0.2.6", HomeStripText.shortVersion("0.2.6-beta"))
    }
}
