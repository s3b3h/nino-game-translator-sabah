// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.data

/**
 * Ayarlar › Sıfırla (Mac ile aynı iki seçenek). Saf veri işlemi; çeviriyi durdurmak ve kurulum ekranını açmak çağıranın
 * işidir.
 *
 * Kalanlar (Mac'te de kalır): çeviri dili ve motoru, API anahtarları, altyazı görünümü, okunan alanlar, paketler,
 * geçmiş, bildirim ve ekran ayarları.
 */
object SetupReset {
    /** TV ile kurulan bağ: kurulu TV uygulaması, TV adı, LG oturumları, kurulum markası. */
    private fun tvKeys(settings: Settings): List<String> =
        Settings.K.TV_APP_KEYS + listOf(Settings.K.TV_NAME, Settings.K.TV_INSTALL_BRAND) +
            settings.store.keys().filter { it.startsWith(Settings.K.LG_SESSION_PREFIX) }

    /**
     * "Kurulumu TV adımından yinele": PS5, hesap ve eşleşme kalır; TV ile bağ ve "kurulum bitti" silinir. Kurulum TV
     * adımından (Gösterim/TV seçimi) devam eder.
     */
    fun fromTv(settings: Settings) {
        val keys = tvKeys(settings) + listOf(Settings.K.TARGET, Settings.K.ONBOARDED)
        settings.store.editNow(keys) { keys.forEach { remove(it) } }
    }

    /**
     * "Tümünü sıfırla": Nino PS5'i (Xbox'ı), hesabı ve TV ile bağı unutur; PS5 giriş şifresi de silinir. Kurulum ilk
     * adımdan (karşılama) başlar.
     */
    fun everything(settings: Settings, secrets: Secrets) {
        secrets.setAccountId(null)
        secrets.setConsole(null)
        secrets.setLoginPasscode(null)
        secrets.clearXboxToken()
        val keys = tvKeys(settings) + listOf(
            Settings.K.TARGET, Settings.K.ONBOARDED, Settings.K.SETUP_SKIPPED, Settings.K.WELCOME_SEEN,
            Settings.K.CONSOLE_ASKED, Settings.K.PLATFORM, Settings.K.VIDEO_SOURCE, Settings.K.XBOX_CONSOLE,
            // Oda adı kalır; ilk kurulumdaki gibi bir kez daha sorulur.
            Settings.K.ROOM_NAME_ASKED,
        )
        settings.store.editNow(keys) { keys.forEach { remove(it) } }
    }
}
