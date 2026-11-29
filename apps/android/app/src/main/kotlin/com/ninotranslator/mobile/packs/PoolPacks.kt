// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.packs

import android.content.Context
import com.ninotranslator.core.http.UrlConnectionTransport
import com.ninotranslator.core.packs.PackStore
import com.ninotranslator.core.pool.PoolEndpoint
import com.ninotranslator.core.translation.TargetLanguage
import com.ninotranslator.mobile.BuildConfig
import com.ninotranslator.mobile.data.Nino
import java.io.File

/**
 * Oyun paketleri havuzdan iner (uygulamayla paket gelmez). İnenler `files/packs-remote/` içinde durur; eski
 * sürümün indirdiği paketler de aynı yerden okunmaya devam eder. Paketler Türkçe ve Arapça; Arapça paketler
 * `files/packs-ar/packs-remote/` içinde ayrı durur (kimlikler iki dilde aynı, `packs.state` tek dillidir).
 * İçe aktarılan (topluluk) paketleri Türkçedir, Arapçada okunmaz.
 */
object PoolPacks {
    /** Paket dili; paketsiz dillerde null. */
    fun language(target: TargetLanguage): String? = if (target.hasPacks) target.code else null

    fun store(context: Context, target: TargetLanguage = currentTarget()): PackStore {
        val files = context.applicationContext.filesDir
        val lang = language(target) ?: "tr"
        val dir = if (lang == "tr") files else File(files, "packs-$lang")
        return PackStore(
            dir, emptyList(), UrlConnectionTransport, PoolEndpoint.resolve(files),
            lang = lang, userAgent = PoolEndpoint.userAgent(BuildConfig.VERSION_NAME),
        )
    }

    private fun currentTarget(): TargetLanguage =
        runCatching { TargetLanguage.of(Nino.settings.targetLanguage) }.getOrNull() ?: TargetLanguage.TR
}
