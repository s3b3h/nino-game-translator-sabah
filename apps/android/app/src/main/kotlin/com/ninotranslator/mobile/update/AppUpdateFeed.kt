// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.update

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.ninotranslator.core.http.HttpRequest
import com.ninotranslator.core.http.HttpTransport
import com.ninotranslator.core.http.UrlConnectionTransport
import com.ninotranslator.core.json.Json
import com.ninotranslator.core.pool.PoolEndpoint
import com.ninotranslator.core.update.AppRelease
import com.ninotranslator.core.update.AppUpdateOffer
import com.ninotranslator.core.update.TvRelease
import com.ninotranslator.core.update.UpdateBlock
import com.ninotranslator.core.update.UpdateDecision
import com.ninotranslator.core.update.UpdateLevel
import com.ninotranslator.mobile.BuildConfig
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.AppLanguage
import com.ninotranslator.mobile.data.AppLocales
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.ui.MainActivity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.withContext
import java.io.File

/**
 * Telefon güncellemesi: son bilinen sunucu duyurusu (`app_update` tercihleri) + GitHub denetimi → ana ekran kartı.
 * Duyuru `/v1/config`'ten gelir: uygulama öne gelince ([fetch]), ana ekranın indirme sayacında ve çeviri sürerken
 * havuzun ayar okumasında ([record]). Ağ yoksa son bilinen değer kullanılır; hiç değer yoksa kart çıkmaz. Hiçbir durumda
 * uygulama kilitlenmez. Uygulama arka plandayken yeni sürüm görülürse bir kez bildirim gider.
 */
object AppUpdateFeed {
    /** Bildirimden açılınca MainActivity'ye konan işaret: güncelleme hemen başlar. */
    const val EXTRA_START = "com.ninotranslator.mobile.update.START"
    const val CHANNEL_ID = "update"
    private const val NOTIFICATION_ID = 4501
    private const val FETCH_INTERVAL_MS = 10L * 60 * 1000
    /** Bu kadar arka planda kalıp dönmek yeni açılış sayılır (kapatılan kart yeniden çıkar). */
    const val RELAUNCH_AFTER_MS = 30L * 60 * 1000
    /** Yalnız debug: `files/update-override.json` (`{ "update": { … } }`) sunucu duyurusunun yerine geçer. */
    const val OVERRIDE_FILE = "update-override.json"

    @Volatile var http: HttpTransport = UrlConnectionTransport
    private val _offer = MutableStateFlow<AppUpdateOffer?>(null)
    val offer: StateFlow<AppUpdateOffer?> = _offer
    private val _tv = MutableStateFlow<TvRelease?>(null)
    /** TV için son bilinen duyuru (kartın vurgusu). */
    val tv: StateFlow<TvRelease?> = _tv

    /** Bu açılışta kart kapatıldı (sonraki açılışta yeniden çıkar). */
    @Volatile private var dismissed = false
    /** MainActivity görünürken true (bildirim yalnız arka planda). */
    @Volatile var foreground = false
    @Volatile private var fetchedAt = Long.MIN_VALUE / 2
    @Volatile private var installer: String? = null
    @Volatile private var installerRead = false

    /** Uygulama yeni açıldı (etkinlik sıfırdan kuruldu): kapatılan kart yeniden çıkar. */
    fun newLaunch(context: Context) {
        dismissed = false
        refresh(context)
    }

    fun dismiss(context: Context) {
        dismissed = true
        Nino.appUpdate.removeLegacyDismissed()
        refresh(context)
    }

    /** Gelen `update` bloğunu kaydeder ve kartı yeniler; arka plandaysa bildirim. Herhangi bir iş parçacığından. */
    fun record(context: Context, block: UpdateBlock?) {
        if (block != null) Nino.appUpdate.recordRelease(block, System.currentTimeMillis())
        refresh(context)
        maybeNotify(context)
    }

    /** `/v1/config`'i en çok 10 dakikada bir okur. Hata sessizdir (son bilinen değer kalır). */
    suspend fun fetch(context: Context, force: Boolean = false) = withContext(Dispatchers.IO) {
        val now = System.currentTimeMillis()
        if (!force && now - fetchedAt < FETCH_INTERVAL_MS) { refresh(context); return@withContext }
        fetchedAt = now
        val block = runCatching {
            val url = PoolEndpoint.resolve(Nino.filesDir) + "/v1/config"
            val r = http.send(HttpRequest(url, headers = mapOf("User-Agent" to PoolEndpoint.userAgent(BuildConfig.VERSION_NAME)),
                connectTimeoutMs = 10_000, readTimeoutMs = 10_000))
            if (r.ok) UpdateBlock.parse(Json.parseObject(r.text)) else null
        }.onFailure { Log.i(TAG, "sürüm duyurusu alınamadı: ${it.message}") }.getOrNull()
        record(context, block)
    }

    /** Debug sürümünde yerel duyuru var mı (varsa GitHub denetimi de atlanır). */
    fun overridden(context: Context): Boolean = BuildConfig.DEBUG && File(context.filesDir, OVERRIDE_FILE).isFile

    private fun override(context: Context): UpdateBlock? {
        if (!BuildConfig.DEBUG) return null
        val f = File(context.filesDir, OVERRIDE_FILE)
        if (!f.isFile) return null
        return runCatching { UpdateBlock.parse(Json.parseObject(f.readText())) }.getOrNull() ?: UpdateBlock()
    }

    private fun installer(context: Context): String? {
        if (!installerRead) { installer = InstallSource.installer(context); installerRead = true }
        return installer
    }

    /** Kartı son bilinen değerlerden yeniden hesaplar. */
    fun refresh(context: Context) {
        val store = Nino.appUpdate
        val o = override(context)
        val release: AppRelease? = if (o != null) o.android else store.release
        _tv.value = if (o != null) o.tv else store.tvRelease
        val channel = UpdateDecision.channel(BuildConfig.APK_UPDATES, installer(context))
        val language = AppLanguage.uiTag(Nino.settingsOrNull()?.targetLanguage)
        _offer.value = UpdateDecision.offer(BuildConfig.VERSION_NAME, release, if (o != null) null else store.latest, channel, dismissed, language)
    }

    private fun maybeNotify(context: Context) {
        val o = UpdateDecision.offer(BuildConfig.VERSION_NAME, override(context)?.android ?: Nino.appUpdate.release,
            Nino.appUpdate.latest.takeIf { override(context) == null }, UpdateDecision.channel(BuildConfig.APK_UPDATES, installer(context)),
            dismissed = false, language = "en")
        if (!UpdateDecision.shouldNotify(o, foreground, Nino.appUpdate.notifiedVersion)) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val offer = o ?: return
        runCatching {
            val c = AppLocales.wrap(context.applicationContext)
            val nm = c.getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                nm.createNotificationChannel(NotificationChannel(CHANNEL_ID, c.getString(R.string.update_channel), NotificationManager.IMPORTANCE_DEFAULT))
            }
            val open = PendingIntent.getActivity(c, 7, Intent(c, MainActivity::class.java).putExtra(EXTRA_START, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val n = NotificationCompat.Builder(c, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(c.getString(R.string.update_notify_title))
                .setContentText(c.getString(if (offer.level == UpdateLevel.IMPORTANT) R.string.update_notify_important else R.string.update_notify_body, offer.version))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
            nm.notify(NOTIFICATION_ID, n)
            Nino.appUpdate.notifiedVersion = offer.version
        }.onFailure { Log.w(TAG, "bildirim gösterilemedi: ${it.message}") }
    }

    private const val TAG = "NinoUpdate"
}
