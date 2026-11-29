// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.update

import com.ninotranslator.core.update.AppRelease
import com.ninotranslator.core.update.TvRelease
import com.ninotranslator.core.update.UpdateBlock
import com.ninotranslator.mobile.data.AppUpdateStore
import com.ninotranslator.mobile.data.FakePrefs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** `app_update` tercihlerindeki son bilinen sunucu duyurusu. */
class AppUpdateStoreTest {
    private val now = 1_795_370_645_000L

    @Test fun nothingKnownAtFirst() {
        val u = AppUpdateStore(FakePrefs())
        assertNull(u.release)
        assertNull(u.tvRelease)
        assertNull(u.notifiedVersion)
    }

    @Test fun lastKnownSurvivesMissingBlock() {
        val p = FakePrefs()
        val u = AppUpdateStore(p)
        val a = AppRelease("4.6.0", "4.7.0", 29_360_128L, mapOf("tr" to "Düzeltmeler", "ar" to "إصلاحات"), "https://example.org/n.apk")
        assertTrue(u.recordRelease(UpdateBlock(a, TvRelease("4.0.3", "4.0.5")), now))
        // Config gelmedi ya da `update` yok: değer korunur.
        assertFalse(u.recordRelease(null, now + 1))
        val again = AppUpdateStore(p)
        assertEquals(a, again.release)
        assertEquals(TvRelease("4.0.3", "4.0.5"), again.tvRelease)
        // Aynı değer yeniden gelince "değişmedi".
        assertFalse(again.recordRelease(UpdateBlock(a, TvRelease("4.0.3", "4.0.5")), now + 2))
    }

    @Test fun newBlockReplacesFields() {
        val u = AppUpdateStore(FakePrefs())
        u.recordRelease(UpdateBlock(AppRelease("4.6.0", "4.7.0", 10L, mapOf("en" to "x"), null), null), now)
        u.recordRelease(UpdateBlock(AppRelease(null, "4.8.0"), null), now + 1)
        assertEquals(AppRelease(null, "4.8.0"), u.release)
        assertEquals(TvRelease(null, null), u.tvRelease)
    }

    @Test fun legacyKeysUntouched() {
        val p = FakePrefs(mapOf("dismissed" to "0.2.5", "latest" to "0.2.6"))
        val u = AppUpdateStore(p)
        u.recordRelease(UpdateBlock(AppRelease("4.6.0", "4.6.0")), now)
        u.notifiedVersion = "4.6.0"
        assertEquals("0.2.6", u.latest)
        assertTrue(p.contains("dismissed"))
        assertEquals("4.6.0", u.notifiedVersion)
    }
}
