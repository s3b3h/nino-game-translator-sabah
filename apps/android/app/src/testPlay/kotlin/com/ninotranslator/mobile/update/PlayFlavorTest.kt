// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.update

import com.ninotranslator.core.update.UpdateChannel
import com.ninotranslator.core.update.UpdateDecision
import com.ninotranslator.mobile.BuildConfig
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test
import java.io.File

/** Play derlemesi: APK indirme/kurma yok, izin yok, güncelleme hep Play sayfasından. */
class PlayFlavorTest {
    @Test fun noInAppApk() {
        assertFalse(BuildConfig.APK_UPDATES)
        assertNull(FlavorUpdates.apkUpdater)
        assertEquals(UpdateChannel.PLAY_STORE, UpdateDecision.channel(BuildConfig.APK_UPDATES, null))
    }

    @Test fun noInstallPermissionInSources() {
        val manifests = listOf("src/main/AndroidManifest.xml", "src/play/AndroidManifest.xml", "src/debug/AndroidManifest.xml").map(::File)
        for (m in manifests.filter { it.isFile }) assertFalse(m.path, "REQUEST_INSTALL_PACKAGES" in m.readText())
    }
}
