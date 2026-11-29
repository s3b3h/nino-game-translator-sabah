// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.update

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.ninotranslator.core.update.AppUpdateOffer
import com.ninotranslator.core.update.UpdateChannel
import com.ninotranslator.core.update.UpdateDecision
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** Uygulamayı kim kurdu (Play mi, başka bir yer mi). */
object InstallSource {
    fun installer(context: Context): String? = runCatching {
        if (Build.VERSION.SDK_INT >= 30) {
            context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName
        } else {
            @Suppress("DEPRECATION") context.packageManager.getInstallerPackageName(context.packageName)
        }
    }.getOrNull()

    fun fromPlay(context: Context): Boolean = installer(context) == UpdateDecision.PLAY_INSTALLER
}

/** Play akışının görünümü. */
sealed interface PlayUpdateState {
    data object Idle : PlayUpdateState
    /** Play Store açılıyor (arada dönen gösterge). */
    data class Opening(val sizeBytes: Long?) : PlayUpdateState
    /** Play Store da tarayıcı da açılamadı. */
    data object Failed : PlayUpdateState
}

/**
 * Play kurulumunun güncelleme akışı. [immediate] önemli güncelleme, [flexible] sıradan güncelleme içindir. Varsayılan
 * uygulama ikisinde de Play Store sayfasını açar (Play'in uygulama içi güncelleme kütüphanesi kullanılmaz).
 */
interface PlayUpdateFlow {
    val state: StateFlow<PlayUpdateState>
    fun immediate(context: Context, sizeBytes: Long?)
    fun flexible(context: Context, sizeBytes: Long?)
    /** Uygulamaya dönüldü: gösterge kapanır. */
    fun reset()
}

/** Play Store sayfası: önce `market://`, açılmazsa https. */
class StorePageUpdateFlow : PlayUpdateFlow {
    private val _state = MutableStateFlow<PlayUpdateState>(PlayUpdateState.Idle)
    override val state: StateFlow<PlayUpdateState> = _state
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override fun immediate(context: Context, sizeBytes: Long?) = open(context, sizeBytes)
    override fun flexible(context: Context, sizeBytes: Long?) = open(context, sizeBytes)
    override fun reset() { if (_state.value !is PlayUpdateState.Failed) _state.value = PlayUpdateState.Idle }

    private fun open(context: Context, sizeBytes: Long?) {
        _state.value = PlayUpdateState.Opening(sizeBytes)
        val app = context.applicationContext
        scope.launch {
            // Gösterge bir an görünsün; sonra mağaza açılır.
            delay(600)
            val id = app.packageName
            val ok = start(app, "market://details?id=$id") || start(app, "https://play.google.com/store/apps/details?id=$id")
            if (!ok) { _state.value = PlayUpdateState.Failed; return@launch }
            delay(4_000)
            if (_state.value is PlayUpdateState.Opening) _state.value = PlayUpdateState.Idle
        }
    }

    private fun start(context: Context, url: String): Boolean = runCatching {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    }.getOrDefault(false)
}

/** Uygulama içi APK indirme ve kurulumunun görünümü (yalnız `sideload` derlemesinde dolar). */
sealed interface ApkUpdateState {
    data object Idle : ApkUpdateState
    /** [total] null: boyut bilinmiyor. */
    data class Downloading(val done: Long, val total: Long?) : ApkUpdateState
    /** "Bilinmeyen kaynaklar" izni yok; ayar sayfası açıldı. Dönünce kurulum kendiliğinden sürer. */
    data object NeedsPermission : ApkUpdateState
    /** Android'in kurulum penceresi açıldı; kullanıcı "Yükle"ye basacak. */
    data object Installing : ApkUpdateState
    data class Failed(val reason: ApkFailure) : ApkUpdateState
}

enum class ApkFailure { OFFLINE, SERVER, SPACE, BAD_FILE, INSTALLER }

/** Uygulama içi APK güncelleyicisi. */
interface ApkUpdater {
    val state: StateFlow<ApkUpdateState>
    /** İndirir (inmişse yeniden indirmez) ve kurulum penceresini açar. */
    fun start(context: Context, offer: AppUpdateOffer)
    /** Uygulamaya dönüldü: izin verildiyse kuruluma devam eder. */
    fun resume(context: Context)
}

/** Kartın ve bildirimin ortak "Güncelle" düğmesi. */
object AppUpdateActions {
    val play: PlayUpdateFlow by lazy { StorePageUpdateFlow() }

    /** Bu derlemede uygulama içi APK kurulumu varsa onun güncelleyicisi. */
    val apk: ApkUpdater? get() = FlavorUpdates.apkUpdater

    fun start(context: Context, offer: AppUpdateOffer) {
        val apk = apk
        if (offer.channel == UpdateChannel.APK && apk != null) apk.start(context, offer)
        else if (offer.level == com.ninotranslator.core.update.UpdateLevel.IMPORTANT) play.immediate(context, offer.sizeBytes)
        else play.flexible(context, offer.sizeBytes)
    }

    fun resume(context: Context) {
        play.reset()
        apk?.resume(context)
    }
}
