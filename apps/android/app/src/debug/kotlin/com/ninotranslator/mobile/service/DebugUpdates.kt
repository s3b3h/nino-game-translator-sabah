// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import android.content.Context
import android.content.Intent
import com.ninotranslator.core.json.Json
import com.ninotranslator.mobile.data.InstalledTv
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.data.TvBrand
import com.ninotranslator.mobile.tv.TvAppVersions
import com.ninotranslator.mobile.tv.TvUpdateNotice
import com.ninotranslator.mobile.tv.install.NotReadyTvInstaller
import com.ninotranslator.mobile.tv.install.TvCandidate
import com.ninotranslator.mobile.tv.install.TvInstallRequest
import com.ninotranslator.mobile.tv.install.TvInstallResult
import com.ninotranslator.mobile.tv.install.TvInstallStep
import com.ninotranslator.mobile.tv.install.TvInstaller
import com.ninotranslator.mobile.tv.install.TvInstallers
import com.ninotranslator.mobile.tv.install.TvTransferMeter
import com.ninotranslator.mobile.update.AppUpdateFeed
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.StateFlow
import java.io.File
import java.io.InputStream

/**
 * Yalnız debug: güncelleme kartlarını sunucusuz denemek için `DebugDemoActivity` ekstraları.
 * - `updateMin`, `updateLatest`, `updateSize` (long, bayt), `updateUrl`, `updateNotes` (tüm dillere aynı not),
 *   `tvMin`, `tvLatest` → `files/update-override.json` yazılır; sunucu duyurusunun yerine geçer (GitHub sorulmaz).
 * - `updateClear` (true) → yerel duyuru ve "bildirimi gitti" kaydı silinir.
 * - `tvFake` (TV'deki sürüm, ör. 1.0.0), `tvFakePhone` (telefondaki TV paketi, varsayılan 4.5.0) → sahte TV kartı;
 *   kurulum düğmesi 30 MB'lık sahte bir gönderim yapar (adım + yüzde + MB görünür).
 */
object DebugUpdates {
    private val keys = listOf("updateMin", "updateLatest", "updateSize", "updateUrl", "updateNotes", "tvMin", "tvLatest", "updateClear", "tvFake")

    fun wants(intent: Intent): Boolean = keys.any { intent.hasExtra(it) }

    fun handle(context: Context, i: Intent) {
        val file = File(context.filesDir, AppUpdateFeed.OVERRIDE_FILE)
        if (i.getBooleanExtra("updateClear", false)) {
            file.delete()
            Nino.appUpdate.notifiedVersion = null
        }
        val android = LinkedHashMap<String, Any?>()
        i.getStringExtra("updateMin")?.let { android["min"] = it }
        i.getStringExtra("updateLatest")?.let { android["latest"] = it }
        if (i.hasExtra("updateSize")) android["size"] = i.getLongExtra("updateSize", 0L)
        i.getStringExtra("updateUrl")?.let { android["url"] = it }
        i.getStringExtra("updateNotes")?.let { n -> android["notes"] = mapOf("tr" to n, "en" to n) }
        val tv = LinkedHashMap<String, Any?>()
        i.getStringExtra("tvMin")?.let { tv["min"] = it }
        i.getStringExtra("tvLatest")?.let { tv["latest"] = it }
        if (android.isNotEmpty() || tv.isNotEmpty()) {
            val update = LinkedHashMap<String, Any?>()
            if (android.isNotEmpty()) update["android"] = android
            if (tv.isNotEmpty()) update["tv"] = tv
            file.writeText(Json.write(mapOf("update" to update)))
        }
        i.getStringExtra("tvFake")?.let { v ->
            val phone = i.getStringExtra("tvFakePhone") ?: "4.5.0"
            val host = "10.0.2.99"
            TvInstallers.current = FakeTvInstaller(phone)
            Nino.settings.installedTv = InstalledTv(TvBrand.ANDROID_TV, host, 5555, v)
            TvAppVersions.notice.value = TvUpdateNotice(TvBrand.ANDROID_TV, v, phone, host, 5555, saved = true, name = "Salon TV")
        }
        AppUpdateFeed.record(context.applicationContext, null)
    }

    /** Ağsız sahte kurucu: adımlar ve 30 MB'lık yavaş bir gönderim. */
    private class FakeTvInstaller(private val phone: String) : TvInstaller {
        override suspend fun discover(brand: TvBrand): List<TvCandidate> = emptyList()
        override fun hasLgKey(address: String) = false
        override val samsungSignInUrl: StateFlow<String?> get() = NotReadyTvInstaller.samsungSignInUrl
        override fun cancelSamsungSignIn() {}

        override suspend fun install(request: TvInstallRequest, onStep: (TvInstallStep) -> Unit): TvInstallResult {
            onStep(TvInstallStep.CONNECTING); delay(1_200)
            onStep(TvInstallStep.READING); delay(800)
            onStep(TvInstallStep.INSTALLING)
            val total = 30L * 1024 * 1024
            TvTransferMeter.wrap(Slow(total), total).use { s -> val b = ByteArray(64 * 1024); while (s.read(b) >= 0) Unit }
            onStep(TvInstallStep.LAUNCHING); delay(800)
            return TvInstallResult(phone, alreadyInstalled = false, host = request.address.substringBefore(':'), port = 5555)
        }
    }

    /** Saniyede ~1 MB veren boş akış. */
    private class Slow(private var left: Long) : InputStream() {
        override fun read(): Int = if (left-- > 0) 0 else -1
        override fun read(b: ByteArray, off: Int, len: Int): Int {
            if (left <= 0) return -1
            Thread.sleep(60)
            val n = minOf(len.toLong(), left, 64L * 1024).toInt()
            left -= n
            return n
        }
    }
}
