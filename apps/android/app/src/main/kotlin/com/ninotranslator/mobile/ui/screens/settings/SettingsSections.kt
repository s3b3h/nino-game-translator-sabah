// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.settings

import com.ninotranslator.mobile.data.SubtitleTarget

// Ayarlar'ın bölümleri ve sırası (Mac'in Ayarlar listesi gibi: liste → bölüm sayfası). Saf model; testli.

enum class SettingsSection {
    CONNECTION, PASSCODE, APPEARANCE, AREA, TRANSLATION, DISPLAY, HEALTH, UPDATES, ASK_NINO, REPORT, ABOUT, RESET, INTERFACE;

    /** Ayrı ekranı olan bölümler: liste satırı o ekranı açar (Mac'te de ayrı sayfadır). */
    val opensOwnScreen: Boolean get() = this == HEALTH || this == ASK_NINO || this == REPORT

    /** Listede görünmez (sayfası duruyor; Mac'teki "Arayüz" gibi). */
    val isTuckedAway: Boolean get() = this == INTERFACE

    companion object {
        /** Kayıtlı ad → bölüm; tanınmayan ya da boş → null (liste). */
        fun parse(name: String?): SettingsSection? = entries.firstOrNull { it.name == name }
    }
}

object SettingsSections {
    /**
     * Listenin grupları, yukarıdan aşağı (Mac sırası; Mac'teki OBS katmanının yerinde Gösterim). Gizli bölümler süzülür.
     */
    val groups: List<List<SettingsSection>> = listOf(
        listOf(SettingsSection.CONNECTION, SettingsSection.PASSCODE),
        // Altyazının yeri (okunan alan ve ek alanlar) Bağlantı'nın altındaydı, bulunamıyordu (4.5.4 bildirimleri): kendi satırı.
        listOf(SettingsSection.APPEARANCE, SettingsSection.AREA, SettingsSection.TRANSLATION, SettingsSection.INTERFACE),
        listOf(SettingsSection.DISPLAY),
        listOf(SettingsSection.HEALTH, SettingsSection.UPDATES, SettingsSection.ASK_NINO, SettingsSection.REPORT,
            SettingsSection.ABOUT),
        listOf(SettingsSection.RESET),
    ).map { g -> g.filterNot { it.isTuckedAway } }.filter { it.isNotEmpty() }

    /** Bağlantı sayfasının kartları, sırasıyla. Gösterim kendi bölümündedir. */
    enum class ConnectionCard { CONSOLE, TV, XBOX }

    /** Bağlantı kartları: Xbox kartı yalnız Xbox seçiliyken. */
    fun connectionCards(xbox: Boolean): List<ConnectionCard> =
        ConnectionCard.entries.filter { it != ConnectionCard.XBOX || xbox }

    /** Gösterim seçicisinin sırası: TV, Bu telefon, İkisi de. */
    val outputs = listOf(SubtitleTarget.TV, SubtitleTarget.PHONE, SubtitleTarget.BOTH)
}
