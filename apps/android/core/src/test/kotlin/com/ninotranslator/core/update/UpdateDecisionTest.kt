// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.update

import com.ninotranslator.core.json.Json
import com.ninotranslator.core.pool.PoolConfig
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UpdateDecisionTest {
    private val apk = UpdateChannel.APK
    private val play = UpdateChannel.PLAY_STORE

    @Test fun versionCompare() {
        assertTrue(Versions.isNewer("4.10.0", "4.9.9"))
        assertTrue(Versions.isNewer("4.5.1", "4.5"))
        assertEquals(0, Versions.compare("4.5", "4.5.0"))
        assertEquals(0, Versions.compare("v4.5.0", "4.5.0"))
        assertTrue(Versions.isNewer("0.2.6", "0.1.0-beta.37"))
        assertTrue(Versions.isNewer("4.5.0", "4.5.0-beta.2"))
        assertFalse(Versions.isNewer("4.5.0-beta.2", "4.5.0"))
        assertFalse(Versions.isNewer("4.5.0", "4.5.0+7"))
    }

    /** Sunucunun gerçek biçimi (yardimci dalı): size 0 = bilinmiyor, ios ve url ayrı. */
    @Test fun parsesServerBlock() {
        val root = Json.parseObject("""{"downloads":12,"update":{
            "android":{"min":"4.0.6","latest":"4.0.6","size":0,"notes":{"tr":"Düzeltmeler","ar":"إصلاحات","en":"Fixes"}},
            "ios":{"min":"4.0.6","latest":"4.0.6","url":"https://apps.apple.com/app/id1"},
            "tv":{"min":"4.0.3","latest":"4.0.3"}}}""")
        val c = PoolConfig.parse(root)
        val a = c.update!!.android!!
        assertEquals("4.0.6", a.min)
        assertEquals("4.0.6", a.latest)
        assertNull("size 0 bilinmiyor", a.size)
        assertEquals("Fixes", a.notes["en"])
        assertNull(a.url)
        assertEquals(TvRelease("4.0.3", "4.0.3"), c.update!!.tv)
        assertEquals(12L, c.downloads)
    }

    @Test fun missingBlockIsNullAndBadValuesIgnored() {
        assertNull(PoolConfig.parse(Json.parseObject("""{"downloads":3}""")).update)
        val b = UpdateBlock.parse(Json.parseObject("""{"update":{"android":{"min":"","latest":"v4.6.0","size":31457280,"url":"ftp://x"}}}""")
        )!!
        assertNull(b.android!!.min)
        assertEquals("4.6.0", b.android!!.latest)
        assertEquals(31_457_280L, b.android!!.size)
        assertNull(b.android!!.url)
        assertNull(b.tv)
    }

    @Test fun belowMinIsImportantButNeverBlocks() {
        val r = AppRelease(min = "4.6.0", latest = "4.7.0", size = 28L * 1_048_576, notes = mapOf("tr" to "Yeni"))
        val o = UpdateDecision.offer("4.5.0", r, null, apk, dismissed = false, language = "tr")!!
        assertEquals("4.7.0", o.version)
        assertEquals(UpdateLevel.IMPORTANT, o.level)
        assertEquals(28L * 1_048_576, o.sizeBytes)
        assertEquals("Yeni", o.notes)
        // Kapatılabilir: önemli güncelleme de bu açılışta gizlenir.
        assertNull(UpdateDecision.offer("4.5.0", r, null, apk, dismissed = true, language = "tr"))
    }

    @Test fun belowLatestIsAvailable() {
        val r = AppRelease(min = "4.0.0", latest = "4.6.0")
        val o = UpdateDecision.offer("4.5.0", r, null, play, false, "en")!!
        assertEquals(UpdateLevel.AVAILABLE, o.level)
        assertEquals("4.6.0", o.version)
        assertNull(o.sizeBytes)
    }

    @Test fun upToDateOrUnknownShowsNothing() {
        assertNull(UpdateDecision.offer("4.6.0", AppRelease("4.0.6", "4.0.6"), null, apk, false, "tr"))
        // Ağsız ve hiç bilinen değer yok: kart yok.
        assertNull(UpdateDecision.offer("4.5.0", null, null, apk, false, "tr"))
        assertNull(UpdateDecision.offer("4.5.0", AppRelease(), null, apk, false, "tr"))
    }

    @Test fun lastKnownGithubCountsOnlyForApk() {
        // Son bilinen sunucu değeri yokken GitHub'daki son sürüm APK kanalında kart çıkarır, Play'de çıkarmaz.
        assertEquals("4.6.0", UpdateDecision.offer("4.5.0", null, "4.6.0", apk, false, "tr")!!.version)
        assertNull(UpdateDecision.offer("4.5.0", null, "4.6.0", play, false, "tr"))
        // GitHub daha yeniyse boyut ve not o sürüme ait değil.
        val o = UpdateDecision.offer("4.5.0", AppRelease(latest = "4.6.0", size = 9, notes = mapOf("en" to "x")), "4.7.0", apk, false, "en")!!
        assertEquals("4.7.0", o.version)
        assertNull(o.sizeBytes)
        assertNull(o.notes)
    }

    @Test fun urlOnlyForApk() {
        val r = AppRelease(latest = "4.6.0", url = "http://127.0.0.1:8000/nino.apk")
        assertEquals("http://127.0.0.1:8000/nino.apk", UpdateDecision.offer("4.5.0", r, null, apk, false, "tr")!!.url)
        assertNull(UpdateDecision.offer("4.5.0", r, null, play, false, "tr")!!.url)
    }

    @Test fun installSourceChoosesChannel() {
        // play derlemesi: her zaman Play sayfası (Play'den de, elle de kurulsa).
        assertEquals(play, UpdateDecision.channel(apkAllowed = false, installer = "com.android.vending"))
        assertEquals(play, UpdateDecision.channel(apkAllowed = false, installer = null))
        // sideload derlemesi: Play'den kurulduysa Play akışı, değilse APK.
        assertEquals(play, UpdateDecision.channel(apkAllowed = true, installer = "com.android.vending"))
        assertEquals(apk, UpdateDecision.channel(apkAllowed = true, installer = "com.google.android.packageinstaller"))
        assertEquals(apk, UpdateDecision.channel(apkAllowed = true, installer = null))
    }

    @Test fun notesLanguage() {
        val n = mapOf("tr" to "TR", "ar" to "AR", "en" to "EN", "id" to "ID", "fil" to "FIL")
        assertEquals("AR", UpdateNotes.pick(n, "ar"))
        assertEquals("ID", UpdateNotes.pick(n, "in"))
        assertEquals("FIL", UpdateNotes.pick(n, "tl"))
        assertEquals("TR", UpdateNotes.pick(n, "tr-TR"))
        assertEquals("EN", UpdateNotes.pick(n, "vi"))
        // Dil de en de yoksa not gösterilmez.
        assertNull(UpdateNotes.pick(mapOf("tr" to "TR"), "nl"))
        assertNull(UpdateNotes.pick(emptyMap(), "tr"))
    }

    @Test fun progressText() {
        val tr = "%1\$s / %2\$s MB · %%%3\$d"
        val en = "%1\$s / %2\$s MB · %3\$d%%"
        val mb = 1_048_576L
        assertEquals("12 / 28 MB · %43", DownloadProgress.format(tr, 12 * mb, 28 * mb))
        assertEquals("12 / 28 MB · 43%", DownloadProgress.format(en, 12 * mb, 28 * mb))
        assertEquals("0 / 28 MB · %0", DownloadProgress.format(tr, 0, 28 * mb))
        assertEquals("28 / 28 MB · %100", DownloadProgress.format(tr, 30 * mb, 28 * mb))
        assertNull(DownloadProgress.format(tr, 5 * mb, null))
        assertNull(DownloadProgress.format(tr, 5 * mb, 0))
        assertEquals("3", DownloadProgress.mb(3 * mb - 1))
        assertEquals(99, DownloadProgress.percent(999, 1000))
        assertEquals(100, DownloadProgress.percent(1000, 1000))
    }

    @Test fun notificationOncePerVersionInBackground() {
        val o = UpdateDecision.offer("4.5.0", AppRelease(latest = "4.6.0"), null, apk, false, "tr")
        assertTrue(UpdateDecision.shouldNotify(o, foreground = false, notifiedVersion = null))
        assertFalse(UpdateDecision.shouldNotify(o, foreground = true, notifiedVersion = null))
        assertFalse(UpdateDecision.shouldNotify(o, foreground = false, notifiedVersion = "4.6.0"))
        assertTrue(UpdateDecision.shouldNotify(o, foreground = false, notifiedVersion = "4.5.9"))
        assertFalse(UpdateDecision.shouldNotify(null, foreground = false, notifiedVersion = null))
    }

    @Test fun tvImportance() {
        assertTrue(UpdateDecision.tvImportant("4.0.1", TvRelease(min = "4.0.3")))
        assertFalse(UpdateDecision.tvImportant("4.0.3", TvRelease(min = "4.0.3")))
        // Sürüm bildirmeyen eski TV min'in altında sayılır.
        assertTrue(UpdateDecision.tvImportant(null, TvRelease(min = "4.0.3")))
        // Duyuru yoksa yalnız sıradan kart.
        assertFalse(UpdateDecision.tvImportant("1.0.0", null))
        assertFalse(UpdateDecision.tvImportant("1.0.0", TvRelease(latest = "4.0.3")))
    }
}
