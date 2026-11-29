// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SetupResetTest {
    private val prefs = FakePrefs()
    private val settings = Settings(prefs) { "tr" }
    private val secrets = Secrets(FakePrefs(), AesGcmCipher(FixedKeySource()))

    /** Kurulumu bitmiş, TV'li, PS5'li bir kullanıcı ve onun kendi seçimleri. */
    private fun fullSetup() {
        settings.welcomeSeen = true
        settings.selectConsoleKind(ConsoleKind.PLAYSTATION)
        settings.completeTargetSelection(SubtitleTarget.BOTH, "Salon TV")
        settings.recordTvInstall(InstalledTv(TvBrand.LG, "192.168.0.50", 3000, "4.5.0"))
        settings.tvInstallBrand = TvBrand.LG
        settings.setLgSessionRenewedAt("192.168.0.50", 1_000L)
        settings.targetLanguage = "tr"
        settings.engine = Engine.GEMINI
        settings.subtitleScale = 120
        settings.tvBackground = 80
        settings.showSpeakerNames = false
        settings.keepScreenOn = false
        secrets.setAccountId(ByteArray(8) { it.toByte() })
        secrets.setConsole(Ps5Registration("192.168.0.20", "PS5-123", ByteArray(16) { 1 }, ByteArray(16) { 2 }))
        secrets.setLoginPasscode("1234")
        secrets.setApiKey(Engine.GEMINI, "AIza-deneme")
        assertEquals(SetupStep.HOME, SetupFlow.next(settings, secrets))
    }

    /** Sıfırlamanın dokunmadığı kullanıcı seçimleri (Mac'te de kalır). */
    private fun assertPreferencesKept() {
        assertEquals("tr", settings.targetLanguage)
        assertEquals(Engine.GEMINI, settings.engine)
        assertEquals("AIza-deneme", secrets.apiKey(Engine.GEMINI))
        assertEquals(120, settings.subtitleScale)
        assertEquals(80, settings.tvBackground)
        assertFalse(settings.showSpeakerNames)
        assertFalse(settings.keepScreenOn)
    }

    @Test fun fromTvForgetsOnlyTheTvLink() {
        fullSetup()
        SetupReset.fromTv(settings)
        // TV bağı ve "kurulum bitti" gitti.
        assertNull(settings.installedTv)
        assertNull(settings.tvName)
        assertNull(settings.tvInstallBrand)
        assertNull(settings.lgSessionRenewedAt("192.168.0.50"))
        assertFalse(settings.onboarded)
        assertFalse(prefs.contains(Settings.K.TARGET))
        // PS5, hesap ve şifre kaldı; kurulum TV adımından sürer.
        assertNotNull(secrets.accountId)
        assertNotNull(secrets.console)
        assertEquals("1234", secrets.loginPasscode)
        assertTrue(settings.welcomeSeen)
        assertEquals(SetupStep.TARGET, SetupFlow.next(settings, secrets))
        assertPreferencesKept()
    }

    @Test fun everythingForgetsConsoleAccountAndTv() {
        fullSetup()
        SetupReset.everything(settings, secrets)
        assertNull(secrets.accountId)
        assertNull(secrets.console)
        assertNull(secrets.loginPasscode)
        assertNull(settings.installedTv)
        assertNull(settings.tvName)
        assertNull(settings.lgSessionRenewedAt("192.168.0.50"))
        assertFalse(settings.onboarded)
        assertFalse(settings.welcomeSeen)
        assertNull(settings.consoleKind)
        // Kurulum ilk adımdan başlar.
        assertEquals(SetupStep.WELCOME, SetupFlow.next(settings, secrets))
        assertPreferencesKept()
    }

    @Test fun everythingAsksRoomNameAgainButKeepsIt() {
        fullSetup()
        settings.roomName = "Yunus"
        settings.roomSignOn = true
        settings.roomNameAsked = true
        SetupReset.everything(settings, secrets)
        assertFalse(settings.roomNameAsked)
        assertEquals("Yunus", settings.roomName)
        assertTrue(settings.roomSignOn)
    }

    @Test fun everythingForgetsXbox() {
        settings.welcomeSeen = true
        settings.selectConsoleKind(ConsoleKind.XBOX)
        settings.xboxConsole = XboxConsole("F4000", "Xbox", "Series X", true, "On")
        secrets.saveXboxTokenResponse(mapOf("access_token" to "a", "refresh_token" to "r", "expires_in" to 3600L))
        SetupReset.everything(settings, secrets)
        assertNull(secrets.xboxToken)
        assertNull(settings.xboxConsole)
        assertEquals(VideoSource.REMOTE_PLAY, settings.videoSource)
        assertNull(settings.consoleKind)
    }

    @Test fun removedAppearanceOptionsUseMacDefaults() {
        // Yazı rengi, yazı tipi ve zemin şekli arayüzde yok: Mac varsayılanı (beyaz, dar, yazıya göre).
        val fresh = Settings(FakePrefs()) { "tr" }
        assertEquals(TextColor.WHITE, fresh.textColor)
        assertEquals(SubtitleFont.CONDENSED, fresh.subtitleFont)
        assertEquals(TvBackgroundShape.FIT, fresh.tvBackgroundShape)
        // Kayıtlı eski değerler okunmaya devam eder.
        val old = Settings(FakePrefs(mapOf(Settings.K.TEXT_COLOR to "YELLOW", Settings.K.SUBTITLE_FONT to "rounded",
            Settings.K.TV_BACKGROUND_SHAPE to "BAND"))) { "tr" }
        assertEquals(TextColor.YELLOW, old.textColor)
        assertEquals(SubtitleFont.ROUNDED, old.subtitleFont)
        assertEquals(TvBackgroundShape.BAND, old.tvBackgroundShape)
    }
}
