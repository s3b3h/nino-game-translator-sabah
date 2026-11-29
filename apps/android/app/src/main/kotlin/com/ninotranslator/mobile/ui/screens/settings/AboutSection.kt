// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.settings

import android.content.Context
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Code
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Handyman
import androidx.compose.material.icons.filled.PanTool
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.core.update.Versions
import com.ninotranslator.mobile.BuildConfig
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.ui.components.GhostButton
import com.ninotranslator.mobile.ui.components.NinoTile
import com.ninotranslator.mobile.ui.components.PrimaryButton
import com.ninotranslator.mobile.ui.screens.Screens
import com.ninotranslator.mobile.ui.theme.NinoColors
import com.ninotranslator.mobile.ui.theme.ninoColors
import com.ninotranslator.mobile.ui.theme.NinoType
import com.ninotranslator.mobile.update.AppUpdateActions
import com.ninotranslator.mobile.update.AppUpdateChecker
import com.ninotranslator.mobile.update.AppUpdateFeed
import com.ninotranslator.core.update.AppUpdateOffer
import com.ninotranslator.mobile.update.InstallSource
import kotlinx.coroutines.launch

/** Hakkında'daki iki ad (bütün dillerde aynı yazılır). */
internal object AboutPeople {
    const val DEVELOPER = "Yunus Demirbağ"
    const val SUPPORTER = "M. Akif Demirbağ"
}

/** Güncelleme denetiminin ekrandaki sonucu (Hakkında ve Yeni Sürümler). */
internal sealed interface UpdateCheck {
    data object Idle : UpdateCheck
    data object Checking : UpdateCheck
    data object UpToDate : UpdateCheck
    data class Available(val version: String) : UpdateCheck
    data object Failed : UpdateCheck
}

/** Nino hakkında (Mac ile aynı): logo ve sürüm, geliştirici ve destek verenler, güncelleme denetimi, bağlantılar ve lisans. */
@Composable
fun AboutSection() {
    val context = LocalContext.current
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Image(painterResource(R.drawable.nino_logo), null, Modifier.size(88.dp).clip(RoundedCornerShape(20.dp)))
        Text("Nino Game Translator", style = NinoType.Title, textAlign = TextAlign.Center)
        Text(BuildConfig.VERSION_NAME, fontSize = 13.sp, color = ninoColors.InkSecondary)
    }
    NinoTile(contentPadding = PaddingValues(0.dp), spacing = 0.dp) {
        PersonRow(Icons.Filled.Handyman, stringResource(R.string.sheet_about_role_developer), AboutPeople.DEVELOPER)
        HorizontalDivider(Modifier.padding(start = 56.dp), color = ninoColors.BorderStrong)
        PersonRow(Icons.Filled.Favorite, stringResource(R.string.sheet_about_role_supporters), AboutPeople.SUPPORTER)
    }
    UpdateCard()
    NinoTile {
        LinkRow(Icons.Filled.Code, stringResource(R.string.sheet_about_source)) { Screens.openUrl(context, context.getString(R.string.url_source)) }
        Text(stringResource(R.string.sheet_about_telemetry), fontSize = 13.sp, color = ninoColors.InkSecondary)
        LinkRow(Icons.Filled.PanTool, stringResource(R.string.sheet_about_privacy)) { Screens.openUrl(context, context.getString(R.string.url_privacy)) }
        // Lisans satırı ve NOTICE'taki telif bildirimi (lisansın istediği atıf; metin tek yerde durur).
        val notice = remember { noticeLine(context) }
        Text(listOfNotNull(stringResource(R.string.sheet_about_license), notice).joinToString("\n"), fontSize = 11.sp,
            color = ninoColors.InkSecondary)
    }
    Text(stringResource(R.string.sheet_about_trademark), Modifier.fillMaxWidth(), fontSize = 11.sp, color = ninoColors.InkSecondary,
        textAlign = TextAlign.Center)
}

/** NOTICE dosyasından telif ve atıf satırı. */
private fun noticeLine(context: Context): String? = runCatching {
    val text = context.assets.open("NOTICE").bufferedReader().use { it.readText() }
    text.split(Regex("""\n\s*\n""")).map { it.replace(Regex("""\s+"""), " ").trim() }
        .filter { it.isNotEmpty() && !it.startsWith("This program is free software") }
        .joinToString("\n") { it.removePrefix("Nino ").takeIf { p -> p.startsWith("Copyright") } ?: it }
}.getOrNull()

@Composable
private fun Badge(icon: ImageVector) {
    Box(Modifier.size(28.dp).clip(RoundedCornerShape(8.dp))
        .background(Brush.verticalGradient(listOf(NinoColors.AccentLight, NinoColors.PackDark))), contentAlignment = Alignment.Center) {
        Icon(icon, null, Modifier.size(15.dp), tint = Color.White)
    }
}

@Composable
private fun PersonRow(icon: ImageVector, role: String, name: String) {
    Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Badge(icon)
        Text(role, Modifier.weight(1f), style = NinoType.Body, color = ninoColors.InkSecondary)
        Text(name, style = NinoType.Body, fontWeight = FontWeight.Bold, color = ninoColors.Ink)
    }
}

@Composable
private fun LinkRow(icon: ImageVector, text: String, onClick: () -> Unit) {
    Row(Modifier.clickable(role = Role.Button, onClick = onClick).padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(icon, null, Modifier.size(16.dp), tint = ninoColors.AccentText)
        Text(text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = ninoColors.AccentText)
    }
}

/** "Güncellemeleri Denetle": ana ekrandaki güncelleme akışıyla aynı denetim; yeni sürüm varsa "Kur" o akışı başlatır. */
@Composable
private fun UpdateCard() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val offer by AppUpdateFeed.offer.collectAsState()
    var check by remember { mutableStateOf<UpdateCheck>(UpdateCheck.Idle) }
    val fromStore = remember { !BuildConfig.APK_UPDATES || InstallSource.fromPlay(context) }
    NinoTile(contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Badge(Icons.Filled.Sync)
            Text(when (val c = check) {
                UpdateCheck.Idle -> BuildConfig.VERSION_NAME
                UpdateCheck.Checking -> stringResource(R.string.sheet_about_update_checking)
                UpdateCheck.UpToDate -> stringResource(R.string.sheet_about_update_up_to_date)
                is UpdateCheck.Available -> stringResource(R.string.sheet_about_update_available, c.version)
                UpdateCheck.Failed -> stringResource(R.string.sheet_about_update_failed)
            }, Modifier.weight(1f), style = NinoType.Body,
                color = if (check is UpdateCheck.Available) ninoColors.Ink else ninoColors.InkSecondary)
        }
        when (check) {
            is UpdateCheck.Available -> PrimaryButton(stringResource(R.string.sheet_about_update_install), {
                installUpdate(context, offer, fromStore)
            })
            else -> GhostButton(stringResource(R.string.sheet_about_update_check), {
                check = UpdateCheck.Checking
                scope.launch { check = checkForUpdates(context) }
            }, enabled = check != UpdateCheck.Checking)
        }
    }
}

/** Zorla denetim: GitHub (APK) ve sürüm duyurusu; daha yeni sürüm, çevrimdışı ya da güncel. */
internal suspend fun checkForUpdates(context: Context): UpdateCheck {
    val outcome = AppUpdateChecker.check(context, force = true)
    AppUpdateFeed.fetch(context, force = true)
    val newer = AppUpdateFeed.offer.value?.version
        ?: Nino.appUpdate.latest?.takeIf { Versions.isNewer(it, BuildConfig.VERSION_NAME) }
    return when {
        newer != null -> UpdateCheck.Available(newer)
        outcome == AppUpdateChecker.Outcome.OFFLINE -> UpdateCheck.Failed
        else -> UpdateCheck.UpToDate
    }
}

/** "Kur"/"İndir": ana ekrandaki güncelleme akışı; duyuru yoksa mağaza ya da APK sayfası. */
internal fun installUpdate(context: Context, offer: AppUpdateOffer?, fromStore: Boolean) {
    when {
        offer != null -> AppUpdateActions.start(context, offer)
        fromStore -> Screens.openUrl(context, "https://play.google.com/store/apps/details?id=${context.packageName}")
        else -> Screens.openUrl(context, AppUpdateChecker.APK)
    }
}
