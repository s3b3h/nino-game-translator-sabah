// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.update

import com.ninotranslator.core.update.UpdateChannel
import com.ninotranslator.core.update.UpdateDecision
import com.ninotranslator.mobile.BuildConfig
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** GitHub (sideload) derlemesi: uygulama içi APK; Play'den kurulduysa yine Play akışı. */
class SideloadFlavorTest {
    @Test fun inAppApkUnlessFromPlay() {
        assertTrue(BuildConfig.APK_UPDATES)
        assertNotNull(FlavorUpdates.apkUpdater)
        assertEquals(UpdateChannel.APK, UpdateDecision.channel(BuildConfig.APK_UPDATES, "com.google.android.packageinstaller"))
        assertEquals(UpdateChannel.PLAY_STORE, UpdateDecision.channel(BuildConfig.APK_UPDATES, "com.android.vending"))
    }

    @Test fun permissionOnlyInSideloadManifest() {
        assertTrue("REQUEST_INSTALL_PACKAGES" in File("src/sideload/AndroidManifest.xml").readText())
    }
}
