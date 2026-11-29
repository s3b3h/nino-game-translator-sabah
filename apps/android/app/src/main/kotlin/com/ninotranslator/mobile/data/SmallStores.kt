// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.data

import android.content.SharedPreferences
import com.ninotranslator.core.json.Json
import com.ninotranslator.core.pool.PoolInstall
import com.ninotranslator.core.update.AppRelease
import com.ninotranslator.core.update.TvRelease
import com.ninotranslator.core.update.UpdateBlock
import java.io.File

/**
 * Tek kurulum kimliği (§1.3): havuz, satır kuyruğu, sorun bildirimi, Nino'ya Sor ve ölçüm aynı UUID'yi kullanır.
 * Sıra: `files/pool/state.json`'daki `install`, `report/install`, `files/translation-pool/install`; ilk geçerli UUID
 * korunur, hiçbiri UUID değilse yenisi üretilir. Seçilen kimlik üç yere de yazılır ([PoolInstall]). Süreçte bir kez seçilir.
 */
class InstallIdentity(private val filesDir: File, report: SharedPreferences) {
    private val store = PrefStore(report)
    @Volatile private var cached: String? = null

    val id: String
        get() = cached ?: synchronized(this) {
            cached ?: PoolInstall.resolve(filesDir, store.string(KEY)).also { v ->
                if (store.string(KEY) != v) store.editNow(listOf(KEY)) { putString(KEY, v) }
                cached = v
            }
        }

    companion object {
        const val FILE = "report"
        const val KEY = "install"
    }
}

/** `app_update` (§1.4): GitHub'dan kurulan kopyanın sürüm denetimi. */
class AppUpdateStore(prefs: SharedPreferences) {
    private val store = PrefStore(prefs)

    val checkedAt: Long get() = store.long(K_CHECKED_AT, 0L)

    /** Başındaki `v` atılmış en son sürüm. */
    val latest: String? get() = store.string(K_LATEST)?.takeIf { it.isNotBlank() }

    /** 0 ya da gelecekteyse hemen; değilse 3 saat dolunca. */
    fun shouldCheck(nowMs: Long): Boolean {
        val at = checkedAt
        return at <= 0L || at > nowMs || nowMs - at >= CHECK_INTERVAL_MS
    }

    /** Yanıt geldi (403 dahil). [latest] null ise yalnız zaman güncellenir (taslak/ön sürüm yazılmaz). */
    fun recordCheck(nowMs: Long, latest: String?) {
        val v = latest?.trim()?.removePrefix("v")?.removePrefix("V")?.takeIf { it.isNotEmpty() }
        store.edit(K_CHECKED_AT, K_LATEST) {
            putLong(K_CHECKED_AT, nowMs)
            if (v != null) putString(K_LATEST, v)
        }
    }

    /** Eski kalıcı gizleme anahtarı; ✕'e basılınca silinir, hiç okunmaz. */
    fun removeLegacyDismissed() = store.remove(K_DISMISSED)

    /** Son bilinen sunucu duyurusu (`/v1/config` → `update.android`); hiç gelmediyse null. */
    val release: AppRelease?
        get() {
            if (!store.has(K_CFG_AT)) return null
            val notes = store.string(K_CFG_NOTES)?.let { t ->
                runCatching { Json.parseObject(t).mapNotNull { (k, v) -> (v as? String)?.let { k to it } }.toMap() }.getOrNull()
            }.orEmpty()
            return AppRelease(store.string(K_CFG_MIN), store.string(K_CFG_LATEST), store.long(K_CFG_SIZE, 0L).takeIf { it > 0 },
                notes, store.string(K_CFG_URL))
        }

    /** Son bilinen TV duyurusu (`update.tv`). */
    val tvRelease: TvRelease?
        get() = if (!store.has(K_CFG_AT)) null else TvRelease(store.string(K_TV_MIN), store.string(K_TV_LATEST))

    /** Gelen `update` bloğunu yazar. Blok yoksa (null) son bilinen değer korunur. Değiştiyse true. */
    fun recordRelease(block: UpdateBlock?, nowMs: Long): Boolean {
        block ?: return false
        val a = block.android
        val t = block.tv
        val before = release to tvRelease
        val keys = listOf(K_CFG_AT, K_CFG_MIN, K_CFG_LATEST, K_CFG_SIZE, K_CFG_NOTES, K_CFG_URL, K_TV_MIN, K_TV_LATEST)
        store.edit(keys) {
            putLong(K_CFG_AT, nowMs)
            fun put(k: String, v: String?) { if (v == null) remove(k) else putString(k, v) }
            put(K_CFG_MIN, a?.min); put(K_CFG_LATEST, a?.latest); put(K_CFG_URL, a?.url)
            val size = a?.size
            if (size != null) putLong(K_CFG_SIZE, size) else remove(K_CFG_SIZE)
            put(K_CFG_NOTES, a?.notes?.takeIf { it.isNotEmpty() }?.let { Json.write(it) })
            put(K_TV_MIN, t?.min); put(K_TV_LATEST, t?.latest)
        }
        return before != (release to tvRelease)
    }

    /** Bildirimi giden son sürüm (aynı sürüm için ikinci bildirim yok). */
    var notifiedVersion: String?
        get() = store.string(K_NOTIFIED)
        set(v) = store.putString(K_NOTIFIED, v)

    companion object {
        const val FILE = "app_update"
        const val K_CHECKED_AT = "checked_at"
        const val K_LATEST = "latest"
        const val K_DISMISSED = "dismissed"
        const val K_CFG_AT = "config_at"
        const val K_CFG_MIN = "config_min"
        const val K_CFG_LATEST = "config_latest"
        const val K_CFG_SIZE = "config_size"
        const val K_CFG_NOTES = "config_notes"
        const val K_CFG_URL = "config_url"
        const val K_TV_MIN = "tv_min"
        const val K_TV_LATEST = "tv_latest"
        const val K_NOTIFIED = "notified_version"
        const val CHECK_INTERVAL_MS = 3L * 60 * 60 * 1000
    }
}
