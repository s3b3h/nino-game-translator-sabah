// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.core.update.AppUpdateOffer
import com.ninotranslator.core.update.DownloadProgress
import com.ninotranslator.core.update.UpdateLevel
import com.ninotranslator.mobile.BuildConfig
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.TvBrand
import com.ninotranslator.mobile.remoteplay.NetworkAddresses
import com.ninotranslator.mobile.tv.TvUpdateNotice
import com.ninotranslator.mobile.tv.install.TvUpdateCardPhase
import com.ninotranslator.mobile.ui.screens.tvinstall.installErrorText
import com.ninotranslator.mobile.ui.screens.tvinstall.stepText
import com.ninotranslator.mobile.ui.theme.NinoColors
import com.ninotranslator.mobile.ui.theme.NinoDimens
import com.ninotranslator.mobile.ui.theme.NinoType
import com.ninotranslator.mobile.ui.theme.pressScale
import com.ninotranslator.mobile.update.ApkFailure
import com.ninotranslator.mobile.update.ApkUpdateState
import com.ninotranslator.mobile.update.PlayUpdateState

private val Warm = Color(0xFFFFB547)
private val CardShape = RoundedCornerShape(24.dp)
private val ButtonShape = RoundedCornerShape(50)

/**
 * Güncelleme kartlarının ortak kabuğu: vurgu renginde degrade, solda maskot, sağ üstte kapatma. [important] ise sıcak
 * renkli kalın çerçeve ve "önemli" etiketi.
 */
@Composable
private fun UpdateBanner(
    title: String,
    important: Boolean,
    badge: String?,
    onClose: (() -> Unit)?,
    content: @Composable ColumnScope.() -> Unit,
) {
    val colors = if (important) listOf(Color(0xFF0B2A6B), Color(0xFF7A2E0E)) else listOf(NinoColors.AccentLight, NinoColors.Navy)
    Column(
        Modifier.fillMaxWidth()
            .shadow(18.dp, CardShape, ambientColor = NinoColors.Navy.copy(alpha = 0.35f), spotColor = NinoColors.Navy.copy(alpha = 0.35f))
            .clip(CardShape)
            .background(Brush.linearGradient(colors))
            .border(if (important) 2.dp else 1.dp, if (important) Warm else Color.White.copy(alpha = 0.22f), CardShape)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(58.dp).clip(RoundedCornerShape(18.dp)).background(Color.White.copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
                Image(painterResource(R.drawable.nino_bot), null, Modifier.size(50.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                badge?.let {
                    Text(it.uppercase(), fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.6.sp,
                        color = if (important) Warm else Color.White.copy(alpha = 0.8f))
                }
                Text(title, style = NinoType.Headline.copy(fontSize = 19.sp, lineHeight = 24.sp), color = Color.White)
            }
            onClose?.let {
                Box(Modifier.size(36.dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = it), contentAlignment = Alignment.Center) {
                    Icon(Icons.Filled.Close, stringResource(R.string.close), Modifier.size(20.dp), tint = Color.White.copy(alpha = 0.85f))
                }
            }
        }
        content()
    }
}

/** Kartın büyük beyaz düğmesi. */
@Composable
private fun BannerButton(text: String, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    Box(
        Modifier.fillMaxWidth().height(NinoDimens.ButtonHeight).pressScale(interaction, true)
            .clip(ButtonShape).background(Color.White)
            .clickable(interaction, indication = null, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = NinoType.Headline, color = NinoColors.Navy, textAlign = TextAlign.Center)
    }
}

/** Dönen gösterge + metin (indirme, Play açılışı, TV kurulumu). */
@Composable
private fun BannerProgress(text: String) {
    Row(Modifier.fillMaxWidth().height(NinoDimens.ButtonHeight).clip(ButtonShape).background(Color.White.copy(alpha = 0.14f))
        .padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        CircularProgressIndicator(Modifier.size(24.dp), color = Color.White, strokeWidth = 3.dp, trackColor = Color.White.copy(alpha = 0.25f))
        Text(text, style = NinoType.Body.copy(fontWeight = FontWeight.SemiBold), color = Color.White)
    }
}

@Composable
private fun BannerText(text: String) {
    Text(text, style = NinoType.Body, color = Color.White.copy(alpha = 0.88f))
}

/** "12 / 28 MB · %43"; toplam bilinmiyorsa "12 MB indi". */
@Composable
fun progressText(done: Long, total: Long?): String =
    DownloadProgress.format(stringResource(R.string.update_progress), done, total)
        ?: stringResource(R.string.update_progress_mb, DownloadProgress.mb(done))

/**
 * Telefon güncelleme kartı (ana ekranın en üstü). Tek "Güncelle" düğmesi: APK derlemesinde indirip kurulum penceresini
 * açar, Play'de mağaza sayfasını. Kapatılabilir; sonraki açılışta yeniden çıkar. Uygulamayı hiçbir zaman kilitlemez.
 */
@Composable
fun AppUpdateCard(offer: AppUpdateOffer, apk: ApkUpdateState, play: PlayUpdateState, onUpdate: () -> Unit, onDismiss: () -> Unit) {
    val important = offer.level == UpdateLevel.IMPORTANT
    val mb = offer.sizeBytes?.let { DownloadProgress.mb(it) }
    val title = when {
        important && mb != null -> stringResource(R.string.update_card_important_size, mb)
        important -> stringResource(R.string.update_card_important)
        mb != null -> stringResource(R.string.update_card_ready_size, mb)
        else -> stringResource(R.string.update_card_ready)
    }
    val busy = apk is ApkUpdateState.Downloading || play is PlayUpdateState.Opening
    UpdateBanner(title, important, stringResource(R.string.update_card_version, offer.version, BuildConfig.VERSION_NAME),
        onClose = if (busy) null else onDismiss) {
        BannerText(offer.notes ?: stringResource(if (important) R.string.update_card_important_body else R.string.update_card_body))
        when {
            apk is ApkUpdateState.Downloading -> BannerProgress(progressText(apk.done, apk.total))
            play is PlayUpdateState.Opening -> BannerProgress(play.sizeBytes?.let { stringResource(R.string.update_play_opening_size, DownloadProgress.mb(it)) }
                ?: stringResource(R.string.update_play_opening))
            apk is ApkUpdateState.Installing -> {
                BannerText(stringResource(R.string.update_install_opened))
                BannerButton(stringResource(R.string.update_install_again), onUpdate)
            }
            apk is ApkUpdateState.NeedsPermission -> {
                BannerText(stringResource(R.string.update_permission_needed))
                BannerButton(stringResource(R.string.update_permission_button), onUpdate)
            }
            apk is ApkUpdateState.Failed -> {
                BannerText(stringResource(when (apk.reason) {
                    ApkFailure.OFFLINE -> R.string.update_err_offline
                    ApkFailure.SERVER -> R.string.update_err_server
                    ApkFailure.SPACE -> R.string.update_err_space
                    ApkFailure.BAD_FILE -> R.string.update_err_bad_file
                    ApkFailure.INSTALLER -> R.string.update_err_installer
                }))
                BannerButton(stringResource(R.string.tvinstall_retry), onUpdate)
            }
            play is PlayUpdateState.Failed -> {
                BannerText(stringResource(R.string.update_play_failed))
                BannerButton(stringResource(R.string.tvinstall_retry), onUpdate)
            }
            else -> BannerButton(stringResource(R.string.app_update_button), onUpdate)
        }
    }
}

/**
 * TV uygulaması güncelleme kartı (§11.2), aynı tarzda ve ana ekranın en üstünde. Tek dokunuşla kurulum; ilerleme
 * adım + yüzde + MB ile. Ek bilgi gerekince [onContinue] kurulum ekranını açar. [important]: TV `update.tv.min`'in altında.
 */
@Composable
fun TvUpdateCard(notice: TvUpdateNotice, phase: TvUpdateCardPhase, important: Boolean, onInstall: () -> Unit, onContinue: () -> Unit, onClose: () -> Unit) {
    val context = LocalContext.current
    val brand = when (notice.brand) { TvBrand.LG -> "LG"; TvBrand.SAMSUNG -> "Samsung"; TvBrand.ANDROID_TV -> "Android TV" }
    UpdateBanner(stringResource(if (important) R.string.tvapp_update_important else R.string.tvapp_update_title), important,
        badge = stringResource(R.string.tvapp_update_short, notice.phoneVersion),
        onClose = if (phase is TvUpdateCardPhase.Done) onClose else null) {
        when (phase) {
            TvUpdateCardPhase.Offer -> {
                BannerText(if (notice.tvVersion != null) stringResource(R.string.tvapp_update_body, brand, notice.tvVersion, notice.phoneVersion)
                    else stringResource(R.string.tvapp_update_body_old, brand, notice.phoneVersion))
                BannerButton(stringResource(R.string.tvapp_update_install), onInstall)
            }
            is TvUpdateCardPhase.Running -> {
                val step = phase.step?.let { stepText(context, it) } ?: stringResource(R.string.tvinstall_step_connecting)
                BannerProgress(if (phase.total > 0 && phase.sent < phase.total) progressText(phase.sent, phase.total) else step)
                if (phase.total > 0 && phase.sent < phase.total) BannerText(step)
                BannerText(stringResource(R.string.tvapp_update_keep_on))
            }
            is TvUpdateCardPhase.Done -> {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Icons.Filled.CheckCircle, null, Modifier.size(24.dp), tint = Color.White)
                    Text(stringResource(if (phase.alreadyInstalled) R.string.tvinstall_up_to_date else R.string.tvinstall_done, phase.version),
                        Modifier.weight(1f), style = NinoType.Body, color = Color.White)
                }
            }
            is TvUpdateCardPhase.Failed -> {
                val ip = remember { NetworkAddresses.pickLocalAddress(NetworkAddresses.systemInterfaces()) ?: "?" }
                if (phase.needsScreen) BannerText(stringResource(R.string.tvapp_update_needs_step))
                BannerText(installErrorText(context, phase.error, notice.brand, ip))
                if (phase.needsScreen) {
                    BannerButton(stringResource(R.string.tvapp_update_continue), onContinue)
                } else {
                    BannerButton(stringResource(R.string.tvinstall_retry), onInstall)
                    Text(stringResource(R.string.tvapp_update_continue), Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onContinue)
                        .padding(vertical = 8.dp), style = NinoType.Body.copy(fontWeight = FontWeight.SemiBold), color = Color.White,
                        textAlign = TextAlign.Center)
                }
            }
        }
    }
}
