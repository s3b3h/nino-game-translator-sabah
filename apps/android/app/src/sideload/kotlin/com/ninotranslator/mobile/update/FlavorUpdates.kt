// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.update

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import com.ninotranslator.core.update.AppUpdateOffer
import com.ninotranslator.mobile.BuildConfig
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.UnknownHostException

/** GitHub (sideload) derlemesi: yeni sürüm uygulama içinde iner, kurulum penceresi kendiliğinden açılır. */
object FlavorUpdates {
    val apkUpdater: ApkUpdater? by lazy { ApkDownloadUpdater() }
}

/**
 * APK indirme ve kurma. Dosya `cache/updates/nino-<sürüm>.apk`'ya iner (yarım iniş `.part`); aynı sürüm inmişse yeniden
 * indirilmez. İnen dosyanın paket adı bu uygulamanınki değilse kurulmaz. Kurulum: FileProvider + ACTION_VIEW (Android'in
 * kendi penceresi). "Bilinmeyen kaynaklar" izni yoksa ayar sayfası açılır; dönünce kurulum sürer.
 */
class ApkDownloadUpdater : ApkUpdater {
    private val _state = MutableStateFlow<ApkUpdateState>(ApkUpdateState.Idle)
    override val state: StateFlow<ApkUpdateState> = _state
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    @Volatile private var job: Job? = null
    @Volatile private var ready: File? = null

    override fun start(context: Context, offer: AppUpdateOffer) {
        if (job?.isActive == true) return
        val app = context.applicationContext
        val url = offer.url ?: AppUpdateChecker.APK
        job = scope.launch {
            val dir = File(app.cacheDir, "updates").apply { mkdirs() }
            val target = File(dir, "nino-${offer.version.filter { it.isLetterOrDigit() || it == '.' || it == '-' }}.apk")
            try {
                if (!(target.isFile && isOurs(app, target))) {
                    dir.listFiles()?.forEach { if (it != target) it.delete() }
                    download(url, target, offer.sizeBytes)
                }
                if (!isOurs(app, target)) {
                    target.delete()
                    _state.value = ApkUpdateState.Failed(ApkFailure.BAD_FILE)
                    return@launch
                }
                ready = target
                install(app, target)
            } catch (e: UnknownHostException) {
                fail(ApkFailure.OFFLINE, e)
            } catch (e: java.net.ConnectException) {
                fail(ApkFailure.OFFLINE, e)
            } catch (e: java.net.SocketTimeoutException) {
                fail(ApkFailure.OFFLINE, e)
            } catch (e: ServerError) {
                fail(ApkFailure.SERVER, e)
            } catch (e: IOException) {
                fail(if (dir.usableSpace < (offer.sizeBytes ?: 0L) + 5_000_000L) ApkFailure.SPACE else ApkFailure.OFFLINE, e)
            }
        }
    }

    override fun resume(context: Context) {
        val s = _state.value
        val file = ready ?: return
        if (s == ApkUpdateState.NeedsPermission && canInstall(context)) scope.launch { install(context.applicationContext, file) }
        // Kurulum penceresi kapatıldıysa kart yeniden "Güncelle" der; dosya hazır, yeniden inmez.
        if (s == ApkUpdateState.Installing) _state.value = ApkUpdateState.Idle
    }

    private fun fail(reason: ApkFailure, e: Exception) {
        Log.w(TAG, "güncelleme inmedi: ${e.javaClass.simpleName} ${e.message}")
        _state.value = ApkUpdateState.Failed(reason)
    }

    private class ServerError(code: Int) : IOException("HTTP $code")

    /** Akışla indirir; ilerleme her 64 KB'de. GitHub yönlendirmeleri (https → https) izlenir. */
    private fun download(url: String, target: File, sizeHint: Long?) {
        val part = File(target.path + ".part")
        part.delete()
        _state.value = ApkUpdateState.Downloading(0, sizeHint)
        var address = url
        var conn: HttpURLConnection? = null
        for (hop in 0 until 5) {
            val c = URL(address).openConnection() as HttpURLConnection
            c.connectTimeout = 15_000
            c.readTimeout = 30_000
            c.instanceFollowRedirects = false
            c.setRequestProperty("User-Agent", "Nino-Android/${BuildConfig.VERSION_NAME}")
            val code = c.responseCode
            if (code in 300..399) {
                val next = c.getHeaderField("Location")
                c.disconnect()
                if (next.isNullOrBlank()) throw ServerError(code)
                address = URL(URL(address), next).toString()
                continue
            }
            if (code !in 200..299) { c.disconnect(); throw ServerError(code) }
            conn = c
            break
        }
        val c = conn ?: throw ServerError(310)
        try {
            val length = c.contentLengthLong.takeIf { it > 0 }
            // Duyurudaki boyut yalnız gösterim içindir; eksik iniş Content-Length'e göre anlaşılır.
            val total = length ?: sizeHint
            var done = 0L
            var shown = 0L
            c.inputStream.use { input ->
                part.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        done += n
                        if (done - shown >= 64 * 1024) { shown = done; _state.value = ApkUpdateState.Downloading(done, total) }
                    }
                }
            }
            _state.value = ApkUpdateState.Downloading(done, total ?: done)
            if (length != null && done < length) throw IOException("eksik indi: $done / $length")
            if (!part.renameTo(target)) throw IOException("dosya yerine konamadı")
        } finally {
            c.disconnect()
            part.delete()
        }
    }

    @Suppress("DEPRECATION")
    private fun isOurs(context: Context, file: File): Boolean =
        runCatching { context.packageManager.getPackageArchiveInfo(file.path, 0)?.packageName == context.packageName }.getOrDefault(false)

    private fun canInstall(context: Context): Boolean =
        Build.VERSION.SDK_INT < 26 || context.packageManager.canRequestPackageInstalls()

    private fun install(context: Context, file: File) {
        if (!canInstall(context)) {
            _state.value = ApkUpdateState.NeedsPermission
            val ok = runCatching {
                context.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }.isSuccess
            if (!ok) _state.value = ApkUpdateState.Failed(ApkFailure.INSTALLER)
            return
        }
        val ok = runCatching {
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.updates", file)
            context.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
        }.onFailure { Log.w(TAG, "kurulum penceresi açılamadı: ${it.message}") }.isSuccess
        _state.value = if (ok) ApkUpdateState.Installing else ApkUpdateState.Failed(ApkFailure.INSTALLER)
    }

    private companion object { const val TAG = "NinoUpdate" }
}
