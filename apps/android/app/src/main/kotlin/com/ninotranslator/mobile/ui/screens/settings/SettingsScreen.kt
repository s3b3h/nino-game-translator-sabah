// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.settings

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Cable
import androidx.compose.material.icons.filled.CropFree
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Dashboard
import androidx.compose.material.icons.filled.Devices
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Feedback
import androidx.compose.material.icons.filled.Forum
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.RestartAlt
import androidx.compose.material.icons.filled.Subtitles
import androidx.compose.material.icons.outlined.ArrowCircleDown
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import com.ninotranslator.mobile.ui.shell.AppSession
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.core.update.UpdateDecision
import com.ninotranslator.mobile.BuildConfig
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.ConsoleKind
import com.ninotranslator.mobile.data.HomeStyle
import com.ninotranslator.mobile.ui.screens.home.suggestedRoomName
import com.ninotranslator.mobile.ui.screens.home.RoomSign
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.data.SetupReset
import com.ninotranslator.mobile.data.TvBrand
import com.ninotranslator.mobile.data.TvDisplayMode
import com.ninotranslator.mobile.data.VideoSource
import com.ninotranslator.mobile.data.XboxQuality
import com.ninotranslator.mobile.service.LiveStatus
import com.ninotranslator.mobile.service.TranslationControl
import com.ninotranslator.mobile.tv.TvAppVersions
import com.ninotranslator.mobile.tv.install.TvInstallers
import com.ninotranslator.mobile.tv.install.TvUpdateAction
import com.ninotranslator.mobile.tv.install.TvUpdatePlan
import com.ninotranslator.mobile.ui.components.DangerButton
import com.ninotranslator.mobile.ui.components.ExtraAreasTile
import com.ninotranslator.mobile.ui.components.NinoRow
import com.ninotranslator.mobile.ui.components.NinoScreen
import com.ninotranslator.mobile.ui.components.NinoTag
import com.ninotranslator.mobile.ui.components.NinoSwitch
import com.ninotranslator.mobile.ui.components.NinoTextField
import com.ninotranslator.mobile.ui.components.NinoTile
import com.ninotranslator.mobile.ui.components.NinoTopBar
import com.ninotranslator.mobile.ui.components.PrimaryButton
import com.ninotranslator.mobile.ui.components.RowList
import com.ninotranslator.mobile.ui.components.SecondaryButton
import com.ninotranslator.mobile.ui.components.SegmentedPicker
import com.ninotranslator.mobile.ui.components.StatusDot
import com.ninotranslator.mobile.ui.components.SubtitleAreaTile
import com.ninotranslator.mobile.ui.components.TileLabel
import com.ninotranslator.mobile.ui.navigation.NinoNavigator
import com.ninotranslator.mobile.ui.navigation.Routes
import com.ninotranslator.mobile.ui.screens.ConfirmDialog
import com.ninotranslator.mobile.ui.screens.Screens
import com.ninotranslator.mobile.ui.screens.SmallNote
import com.ninotranslator.mobile.ui.screens.home.TvUpdateCard
import com.ninotranslator.mobile.ui.screens.profile.SwitchRow
import com.ninotranslator.mobile.ui.screens.tvinstall.TvInstallSession
import com.ninotranslator.mobile.ui.theme.NinoDimens
import com.ninotranslator.mobile.ui.theme.NinoType
import com.ninotranslator.mobile.ui.theme.ninoColors
import com.ninotranslator.mobile.update.AppUpdateFeed
import com.ninotranslator.mobile.update.InstallSource
import com.ninotranslator.mobile.xbox.XboxAccounts
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * Ayarlar (Mac'teki Ayarlar gibi, koyu): üstte büyük "Ayarlar" ve sağda "Bitti"; gruplu liste, renkli kare simgeler.
 * Satır bölüm sayfasını açar (üstte "‹ Ayarlar"); Sistem durumu, Nino'ya Sor ve Hata Bildir kendi ekranlarını açar.
 * Her değişiklik anında kaydedilir. Koyu görünüm NinoApp'teki [com.ninotranslator.mobile.ui.theme.NinoDarkScope]'tan.
 */
@Composable
fun SettingsScreen(nav: NinoNavigator) {
    // Ana ekrandaki "Bu oyun kütüphanede yok" kartından gelindiyse Çeviri bölümü ve API anahtarları açık gelir (bir kez).
    val apiKeysRequested = remember { AppSession.openApiKeys.also { AppSession.openApiKeys = false } }
    var open by rememberSaveable { mutableStateOf(if (apiKeysRequested) SettingsSection.TRANSLATION.name else null) }
    val section = SettingsSection.parse(open)
    BackHandler(enabled = section != null) { open = null }
    // Liste ve her bölüm kendi kaydırma yerinden başlar.
    val scroll = remember(section) { ScrollState(0) }

    NinoScreen(scrollState = scroll, contentSpacing = 0.dp, topBar = {
        SettingsTopBar(section, onBack = { open = null }, onDone = nav::back)
    }) {
        Column(
            Modifier.fillMaxWidth().wrapContentWidth(Alignment.CenterHorizontally).widthIn(max = 640.dp)
                .padding(top = 8.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(if (section == null) 20.dp else NinoDimens.TileGap),
        ) {
            when (section) {
                null -> SettingsList { s ->
                    when (s) {
                        SettingsSection.HEALTH -> nav.open(Routes.HEALTH)
                        SettingsSection.ASK_NINO -> nav.open(Routes.ASK_NINO)
                        SettingsSection.REPORT -> nav.open(Routes.REPORT)
                        else -> open = s.name
                    }
                }
                else -> {
                    SectionHeader(section)
                    SectionContent(section, nav, apiKeysRequested)
                }
            }
        }
    }
}

@Composable
private fun SectionContent(section: SettingsSection, nav: NinoNavigator, focusApiKeys: Boolean = false) {
    when (section) {
        SettingsSection.CONNECTION -> ConnectionSection(nav)
        SettingsSection.PASSCODE -> PasscodeTile()
        SettingsSection.APPEARANCE -> AppearanceTile()
        SettingsSection.AREA -> { SubtitleAreaTile(); ExtraAreasTile() }
        SettingsSection.TRANSLATION -> TranslationSection(focusApiKeys)
        SettingsSection.DISPLAY -> OutputCard()
        SettingsSection.UPDATES -> UpdatesSection()
        SettingsSection.ABOUT -> AboutSection()
        SettingsSection.RESET -> ResetSection(nav)
        SettingsSection.INTERFACE -> { InterfaceTile(); RoomSignTile() }
        // Ayrı ekranlar: buraya gelinirse (eski kayıtlı durum) o ekranı açan düğme.
        SettingsSection.HEALTH, SettingsSection.ASK_NINO, SettingsSection.REPORT ->
            PrimaryButton(stringResource(sectionTitle(section)), {
                nav.open(when (section) {
                    SettingsSection.HEALTH -> Routes.HEALTH
                    SettingsSection.ASK_NINO -> Routes.ASK_NINO
                    else -> Routes.REPORT
                })
            })
    }
}

internal fun sectionTitle(s: SettingsSection): Int = when (s) {
    SettingsSection.CONNECTION -> R.string.set_section_connection
    SettingsSection.PASSCODE -> R.string.set_section_passcode
    SettingsSection.APPEARANCE -> R.string.set_section_appearance
    SettingsSection.AREA -> R.string.area_title
    SettingsSection.TRANSLATION -> R.string.set_section_translation
    SettingsSection.DISPLAY -> R.string.set_section_display
    SettingsSection.HEALTH -> R.string.set_section_health
    SettingsSection.UPDATES -> R.string.set_section_updates
    SettingsSection.ASK_NINO -> R.string.set_section_ask_nino
    SettingsSection.REPORT -> R.string.set_section_report
    SettingsSection.ABOUT -> R.string.set_section_about
    SettingsSection.RESET -> R.string.set_section_reset
    SettingsSection.INTERFACE -> R.string.nino_interface
}

/** Mac'teki simge ve renkler (SF Symbols karşılıkları). */
private fun sectionIcon(s: SettingsSection): Pair<ImageVector, Color> = when (s) {
    SettingsSection.CONNECTION -> Icons.Filled.Cable to Color(0xFF1A73F2)
    SettingsSection.PASSCODE -> Icons.Outlined.Lock to Color(0xFF4D5973)
    SettingsSection.APPEARANCE -> Icons.Filled.Subtitles to Color(0xFF0070D1)
    SettingsSection.AREA -> Icons.Filled.CropFree to Color(0xFF1F9E5C)
    SettingsSection.TRANSLATION -> Icons.Filled.Language to Color(0xFF009EBF)
    SettingsSection.DISPLAY -> Icons.Filled.Devices to Color(0xFF5C4DF2)
    SettingsSection.HEALTH -> Icons.Filled.MonitorHeart to Color(0xFFF24D73)
    SettingsSection.UPDATES -> Icons.Outlined.ArrowCircleDown to Color(0xFF1F9E5C)
    SettingsSection.ASK_NINO -> Icons.Filled.Forum to Color(0xFF0070D1)
    SettingsSection.REPORT -> Icons.Filled.Feedback to Color(0xFFF59E1F)
    SettingsSection.ABOUT -> Icons.Outlined.Info to Color(0xFF738099)
    SettingsSection.RESET -> Icons.Filled.RestartAlt to Color(0xFFE64D47)
    SettingsSection.INTERFACE -> Icons.Filled.Dashboard to Color(0xFF5C4DF2)
}

// ---- Üst satır, liste ve bölüm başı ----

/** Üst satır: listede büyük "Ayarlar", bölümde "‹ Ayarlar"; sağda her zaman "Bitti" (Ayarlar'ı kapatır). */
@Composable
private fun SettingsTopBar(section: SettingsSection?, onBack: () -> Unit, onDone: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = NinoDimens.TopBarHeight), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.weight(1f)) {
            if (section == null) {
                Text(stringResource(R.string.settings), Modifier.semantics { heading() }, fontSize = 28.sp,
                    lineHeight = 34.sp, fontWeight = FontWeight.Bold, color = ninoColors.Ink, maxLines = 1,
                    overflow = TextOverflow.Ellipsis)
            } else {
                Row(Modifier.clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = onBack)
                    .padding(vertical = 8.dp, horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, null, Modifier.size(24.dp), tint = ninoColors.AccentText)
                    Text(stringResource(R.string.settings), fontSize = 17.sp, fontWeight = FontWeight.SemiBold,
                        color = ninoColors.AccentText, maxLines = 1)
                }
            }
        }
        DoneButton(onDone)
    }
}

/** "Bitti": Mac'teki mavi birincil düğme, küçük hap. */
@Composable
private fun DoneButton(onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    Box(
        Modifier.heightIn(min = 40.dp)
            .shadow(10.dp, shape, ambientColor = ninoColors.Accent.copy(alpha = 0.35f), spotColor = ninoColors.Accent.copy(alpha = 0.35f))
            .clip(shape)
            .background(Brush.verticalGradient(listOf(ninoColors.PrimaryTop, ninoColors.PrimaryBottom)))
            .border(1.dp, Color.White.copy(alpha = 0.18f), shape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 9.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(stringResource(R.string.set_done), fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Color.White)
    }
}

/** Renkli kare simge: listede 30 dp (yukarıdan aşağı hafif degrade), bölüm başında 40 dp. */
@Composable
private fun SectionIcon(section: SettingsSection, large: Boolean = false) {
    val (icon, color) = sectionIcon(section)
    val size = if (large) 40.dp else 30.dp
    Box(Modifier.size(size).clip(RoundedCornerShape(if (large) 11.dp else 8.dp))
        .background(Brush.verticalGradient(listOf(color.copy(alpha = 0.85f), color))), contentAlignment = Alignment.Center) {
        Icon(icon, null, Modifier.size(if (large) 22.dp else 18.dp), tint = Color.White)
    }
}

/** Bölüm sayfasının başı: 40 dp renkli kare ve kalın ad. */
@Composable
private fun SectionHeader(section: SettingsSection) {
    Row(Modifier.fillMaxWidth().padding(bottom = 4.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionIcon(section, large = true)
        Text(stringResource(sectionTitle(section)), Modifier.weight(1f).semantics { heading() }, fontSize = 24.sp,
            lineHeight = 30.sp, fontWeight = FontWeight.Bold, color = ninoColors.Ink)
    }
}

/** Liste görünümü: her grup ayrı cam kartta; satır renkli simge + ad + ›, aralarda girintili ince çizgi. */
@Composable
private fun SettingsList(onOpen: (SettingsSection) -> Unit) {
    SettingsSections.groups.forEach { group ->
        NinoTile(contentPadding = PaddingValues(0.dp), spacing = 0.dp) {
            group.forEachIndexed { i, s ->
                if (i > 0) HorizontalDivider(Modifier.padding(start = 58.dp), color = ninoColors.BorderStrong.copy(alpha = 0.6f))
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(role = Role.Button) { onOpen(s) }
                        .padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    SectionIcon(s)
                    Text(stringResource(sectionTitle(s)), Modifier.weight(1f), fontSize = 17.sp, lineHeight = 22.sp,
                        color = ninoColors.Ink)
                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = ninoColors.InkSecondary.copy(alpha = 0.7f))
                }
            }
        }
    }
}

// ---- Yeni Sürümler ve Sıfırla (Mac'teki gibi) ----

/** Yeni Sürümler: logo, ad ve sürüm; "Güncellemelere bak"; sonuç (hazır → İndir, güncel, bakılamadı). */
@Composable
private fun UpdatesSection() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val offer by AppUpdateFeed.offer.collectAsState()
    var check by remember { mutableStateOf<UpdateCheck>(UpdateCheck.Idle) }
    val fromStore = remember { !BuildConfig.APK_UPDATES || InstallSource.fromPlay(context) }
    // Arka planda bulunmuş yeni sürüm hemen görünür (Mac'te de durum kendiliğinden gelir).
    val shown = if (check == UpdateCheck.Idle) offer?.let { UpdateCheck.Available(it.version) } ?: check else check
    NinoTile {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Image(painterResource(R.drawable.nino_logo), null, Modifier.size(44.dp).clip(RoundedCornerShape(10.dp)))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Nino Game Translator", style = NinoType.Headline)
                Text(stringResource(R.string.set_updates_version, BuildConfig.VERSION_NAME), fontSize = 14.sp,
                    color = ninoColors.InkSecondary)
            }
        }
        SecondaryButton(stringResource(if (shown == UpdateCheck.Checking) R.string.set_updates_checking else R.string.set_updates_check), {
            check = UpdateCheck.Checking
            scope.launch { check = checkForUpdates(context) }
        }, enabled = shown != UpdateCheck.Checking)
        when (val c = shown) {
            is UpdateCheck.Available -> {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Filled.AutoAwesome, null, Modifier.size(18.dp), tint = ninoColors.AccentText)
                    Text(stringResource(R.string.set_updates_ready, c.version), style = NinoType.Body,
                        fontWeight = FontWeight.Bold)
                }
                PrimaryButton(stringResource(R.string.set_updates_download), { installUpdate(context, offer, fromStore) })
            }
            UpdateCheck.UpToDate -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(Icons.Filled.CheckCircle, null, Modifier.size(18.dp), tint = ninoColors.Success)
                Text(stringResource(R.string.set_updates_up_to_date), style = NinoType.Body, color = ninoColors.Success)
            }
            UpdateCheck.Failed -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(Icons.Filled.ErrorOutline, null, Modifier.size(18.dp), tint = ninoColors.Danger)
                Text(stringResource(R.string.set_updates_failed), style = NinoType.Body, color = ninoColors.Danger)
            }
            UpdateCheck.Idle, UpdateCheck.Checking -> Unit
        }
    }
}

/**
 * Sıfırla (Mac ile aynı): açıklama, "Kurulumu TV adımından yinele" ve onay isteyen "Tümünü sıfırla". İkisi de çeviriyi
 * durdurur ve kurulumu sıradaki adımdan açar.
 */
@Composable
private fun ResetSection(nav: NinoNavigator) {
    val context = LocalContext.current
    var confirming by remember { mutableStateOf(false) }
    fun reset(everything: Boolean) {
        if (LiveStatus.state.value.running) TranslationControl.stop(context)
        if (everything) SetupReset.everything(Nino.settings, Nino.secrets) else SetupReset.fromTv(Nino.settings)
        TvInstallSession.clearFinished()
        nav.restartSetup()
    }
    NinoTile(spacing = 12.dp) {
        Text(stringResource(R.string.set_reset_hint), style = NinoType.Body, color = ninoColors.InkSecondary)
        SecondaryButton(stringResource(R.string.set_reset_from_tv), { reset(everything = false) })
        DangerButton(stringResource(R.string.set_reset_everything), { confirming = true })
    }
    if (confirming) {
        ConfirmDialog(
            title = stringResource(R.string.set_reset_confirm_title),
            body = stringResource(R.string.set_reset_confirm_message),
            confirm = stringResource(R.string.set_reset_everything),
            onConfirm = { confirming = false; reset(everything = true) },
            onDismiss = { confirming = false },
        )
    }
}

// ---- Bağlantı: konsol, Televizyon, Xbox, okunan alanlar; Gösterim ----

@Composable
private fun ConnectionSection(nav: NinoNavigator) {
    val s = Nino.settings
    val rev by s.revision.collectAsState()
    val source = remember(rev) { s.videoSource }
    val xbox = source == VideoSource.XBOX || s.effectiveConsoleKind == ConsoleKind.XBOX
    SettingsSections.connectionCards(xbox).forEach { card ->
        when (card) {
            SettingsSections.ConnectionCard.CONSOLE -> ConsoleCard(nav, xbox)
            SettingsSections.ConnectionCard.TV -> TvCard(nav)
            SettingsSections.ConnectionCard.XBOX -> XboxCard()
        }
    }
}

/** Gösterim (ayrı bölüm): TV / Bu telefon / İkisi de ve "Ekran kapanmasın". */
@Composable
private fun OutputCard() {
    val s = Nino.settings
    val rev by s.revision.collectAsState()
    val target = remember(rev) { s.target }
    NinoTile {
        TileLabel(stringResource(R.string.set_connection_output))
        SegmentedPicker(
            listOf(stringResource(R.string.set_connection_output_tv), stringResource(R.string.main_target_phone),
                stringResource(R.string.set_connection_output_both)),
            SettingsSections.outputs.indexOf(target), { s.target = SettingsSections.outputs[it] },
        )
        LabeledSwitch(stringResource(R.string.settings_screen_on), remember(rev) { s.keepScreenOn }) { s.keepScreenOn = it }
    }
}

@Composable
private fun ConsoleCard(nav: NinoNavigator, xbox: Boolean) {
    val s = Nino.settings
    val secrets = Nino.secrets
    val rev by s.revision.collectAsState()
    val secretRev by secrets.revision.collectAsState()
    val source = remember(rev) { s.videoSource }
    val consoleName = remember(rev, secretRev) {
        if (xbox) s.xboxConsole?.name?.takeIf { it.isNotBlank() } ?: s.xboxConsole?.model else secrets.console?.name
    }
    RowList(rows = listOf(
        {
            NinoRow(stringResource(R.string.set_connection_picture), value = stringResource(when (source) {
                VideoSource.REMOTE_PLAY -> R.string.source_remote_play
                VideoSource.XBOX -> R.string.source_xbox
                VideoSource.CAPTURE_CARD -> R.string.capture_card
            }), onClick = { nav.open(Routes.VIDEO_SOURCE) })
        },
        {
            NinoRow(if (xbox) "Xbox" else stringResource(R.string.settings_ps5), value = consoleName ?: stringResource(R.string.profile_not_paired),
                onClick = nav::openPairing)
        },
    ))
}

/** Televizyon: eşli TV ve durumu, TV uygulamasının güncelleme kartı, Android TV'de katman kipi, kurulum ve deneme. */
@Composable
private fun TvCard(nav: NinoNavigator) {
    val context = LocalContext.current
    val s = Nino.settings
    val rev by s.revision.collectAsState()
    val installed = remember(rev) { s.installedTv }
    val tvName = remember(rev) { s.tvName }
    val connected by remember { LiveStatus.state.map { it.connectedTvs }.distinctUntilChanged() }.collectAsState(0)
    val running by remember { LiveStatus.state.map { it.running }.distinctUntilChanged() }.collectAsState(false)
    val notice by TvAppVersions.state.collectAsState()
    val tvSession by TvInstallSession.state.collectAsState()
    val tvRelease by AppUpdateFeed.tv.collectAsState()
    var testNeedsStart by remember { mutableStateOf(false) }
    val name = tvName ?: installed?.let { listOfNotNull(Screens.brandName(it.brand), it.version).joinToString(" · ") }

    NinoTile {
        TileLabel(stringResource(R.string.set_tv_header))
        if (name != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                StatusDot(if (connected > 0) ninoColors.LiveGreen else ninoColors.Warning)
                Text(name, Modifier.weight(1f), style = NinoType.Headline)
                Text(stringResource(if (connected > 0) R.string.set_tv_connected else R.string.set_tv_waiting),
                    style = NinoType.Body, color = ninoColors.InkSecondary)
            }
        } else {
            SmallNote(stringResource(R.string.set_tv_none))
        }
        // Eski TV uygulaması kuruluysa ana ekrandaki tek tuşlu kart burada da (çeviri sürerken kurulum yok).
        if (!running) {
            (notice ?: tvSession.card)?.let { n ->
                val phase = TvUpdatePlan.phase(n.host, tvSession.request?.address, tvSession.running, tvSession.step,
                    tvSession.result, tvSession.error, tvSession.sent, tvSession.total)
                TvUpdateCard(n, phase, important = UpdateDecision.tvImportant(n.tvVersion, tvRelease),
                    onInstall = {
                        when (val a = TvUpdatePlan.action(n, TvInstallers.current.hasLgKey(n.host))) {
                            is TvUpdateAction.Direct -> TvInstallSession.start(a.request, card = n)
                            is TvUpdateAction.OpenScreen -> nav.open(Routes.tvInstall(a.host))
                        }
                    },
                    onContinue = { nav.open(Routes.tvInstall(n.host)) },
                    onClose = { TvInstallSession.clearFinished() })
            }
        }
        if (installed?.brand == TvBrand.ANDROID_TV) {
            // Bazı Google TV'lerde (TCL) PS5 görüntüsü uygulamanın içinde siyah gelir: altyazı HDMI ekranının üstüne çizilir.
            LabeledSwitch(stringResource(R.string.set_tv_overlay), remember(rev) { s.tvDisplayMode == TvDisplayMode.OVERLAY }) {
                s.tvDisplayMode = if (it) TvDisplayMode.OVERLAY else TvDisplayMode.IN_APP
            }
            SmallNote(stringResource(R.string.set_tv_overlay_hint))
        }
        SecondaryButton(stringResource(R.string.set_tv_open_setup), { nav.open(Routes.tvInstall(notice?.host)) })
        SecondaryButton(stringResource(R.string.settings_test_subtitle), {
            TranslationControl.sendTestSubtitle(context, context.getString(R.string.test_subtitle_text)) { ok -> testNeedsStart = !ok }
        })
        if (testNeedsStart && !running) SmallNote(stringResource(R.string.settings_test_needs_start))
    }
}

/** Xbox: ses bu cihazda, yayın kalitesi (720p), Microsoft çıkışı. */
@Composable
private fun XboxCard() {
    val s = Nino.settings
    val rev by s.revision.collectAsState()
    val secretRev by Nino.secrets.revision.collectAsState()
    var quality by remember(rev) { mutableStateOf(s.xboxQuality) }
    NinoTile {
        TileLabel("Xbox")
        SwitchRow(stringResource(R.string.settings_xbox_audio), stringResource(R.string.settings_xbox_audio_short),
            remember(rev) { s.xboxAudioOnDevice }) { s.xboxAudioOnDevice = it }
        // 720p'de Xbox daha düşük çözünürlük ve bit hızıyla gönderir (sonraki bağlantıda geçerli).
        NinoRow(stringResource(R.string.settings_xbox_quality), value = stringResource(R.string.settings_xbox_quality_note))
        SegmentedPicker(listOf("1080p", "720p"), quality.ordinal, { i ->
            quality = XboxQuality.entries[i]
            s.xboxQuality = quality
        })
        if (remember(secretRev) { Nino.secrets.xboxToken != null }) {
            NinoRow(stringResource(R.string.xbox_sign_out), onClick = { XboxAccounts.current.signOut() })
        }
    }
}

// ---- Arayüz ve PS5 giriş şifresi (eski karolar) ----

/** Arayüz karosu: iki seçenek kutusu (salon / cam düğme önizlemesi) ve ipucu. */
@Composable
private fun InterfaceTile() {
    val s = Nino.settings
    val rev by s.revision.collectAsState()
    val style = remember(rev) { s.homeStyle }
    NinoTile {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            StyleOption(stringResource(R.string.nino_home_living_room), style == HomeStyle.LIVING_ROOM, Modifier.weight(1f),
                { s.homeStyle = HomeStyle.LIVING_ROOM }) {
                Image(painterResource(R.drawable.living_room), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            }
            StyleOption(stringResource(R.string.nino_home_toggle), style == HomeStyle.TOGGLE, Modifier.weight(1f),
                { s.homeStyle = HomeStyle.TOGGLE }) {
                GlassTogglePreview()
            }
        }
        SmallNote(stringResource(if (style == HomeStyle.LIVING_ROOM) R.string.nino_home_living_room_hint else R.string.nino_home_toggle_hint))
    }
}

/** Oyun odası tabelası: aç/kapa ve oda adı (en çok 16 karakter); değişiklik ana ekrana hemen yansır. */
@Composable
private fun RoomSignTile() {
    val s = Nino.settings
    val context = LocalContext.current
    val rev by s.revision.collectAsState()
    val on = remember(rev) { s.roomSignOn }
    var name by remember { mutableStateOf(s.roomName.orEmpty()) }
    NinoTile {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.room_sign), Modifier.weight(1f), style = NinoType.Headline)
            NinoSwitch(on, { v ->
                // Ad yoksa açarken cihaz adından öneri konur.
                if (v && RoomSign.clean(name).isEmpty()) {
                    name = suggestedRoomName(context)
                    s.roomName = RoomSign.clean(name)
                }
                s.roomSignOn = v
            })
        }
        if (on) {
            NinoTextField(name, { v ->
                name = RoomSign.limit(v)
                s.roomName = RoomSign.clean(name)
            }, stringResource(R.string.room_name))
        }
    }
}

@Composable
private fun StyleOption(name: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit, preview: @Composable () -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    Column(
        modifier.clip(shape).border(if (selected) 2.dp else 1.dp, if (selected) ninoColors.Accent else ninoColors.BorderStrong, shape)
            .semantics { this.selected = selected }
            .clickable(role = Role.RadioButton, onClick = onClick).padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(Modifier.fillMaxWidth().height(64.dp).clip(RoundedCornerShape(10.dp)).background(ninoColors.Surface2),
            contentAlignment = Alignment.Center) { preview() }
        Text(name, style = NinoType.Headline, color = if (selected) ninoColors.Accent else ninoColors.Ink)
    }
}

/** Cam düğmenin küçük, etkileşimsiz çizimi: koyu zeminde cam küre (en çok 130 dp). */
@Composable
private fun GlassTogglePreview() {
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(ninoColors.StageTop, ninoColors.StageBottom))),
        contentAlignment = Alignment.Center) {
        Box(Modifier.widthIn(max = 130.dp).fillMaxWidth(0.7f).height(36.dp).clip(RoundedCornerShape(50))
            .background(Color.White.copy(alpha = 0.12f)).border(1.dp, Color.White.copy(alpha = 0.25f), RoundedCornerShape(50)),
            contentAlignment = Alignment.CenterStart) {
            Box(Modifier.padding(4.dp).size(28.dp).clip(CircleShape)
                .background(Brush.radialGradient(listOf(Color.White, ninoColors.AccentLight))))
        }
    }
}

/** PS5 giriş şifresi: yalnız rakam, en çok 4; yazdıkça kaydedilir, boşaltınca silinir. */
@Composable
private fun PasscodeTile() {
    val secrets = Nino.secrets
    val secretRev by secrets.revision.collectAsState()
    val saved = remember(secretRev) { secrets.loginPasscode != null }
    var text by remember { mutableStateOf("") }
    NinoTile {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.settings_passcode), Modifier.weight(1f), style = NinoType.Headline)
            if (saved) NinoTag(stringResource(R.string.settings_key_saved))
        }
        NinoTextField(text, { v ->
            val d = v.filter { it in '0'..'9' }.take(4)
            text = d
            when {
                d.isEmpty() -> secrets.setLoginPasscode(null)
                d.length == 4 -> secrets.setLoginPasscode(d)
            }
        }, stringResource(R.string.settings_passcode_field), secret = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword))
        SmallNote(stringResource(R.string.settings_passcode_note))
    }
}
