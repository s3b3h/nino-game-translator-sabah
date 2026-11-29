// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ArrowCircleDown
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.CheckCircleOutline
import androidx.compose.material.icons.filled.OpenInFull
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.ScreenRotation
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.BuildConfig
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.ui.shell.RobotButton
import com.ninotranslator.mobile.ui.shell.RobotLayout
import com.ninotranslator.mobile.data.VideoSource
import com.ninotranslator.mobile.ui.components.IconTextButton
import com.ninotranslator.mobile.ui.components.NinoIconButton
import com.ninotranslator.mobile.ui.theme.LocalAnimationsEnabled

/**
 * Ana ekranın başlığı (Mac §3.1, `HomeHeader`): logo, "Nino" ve altında "GAME TRANSLATOR" (çevrilmez), onun altında
 * sürüm hapı; sağda yuvarlak cam düğmeler (Geçmiş, Ayarlar ve telefona özgü Profil). Dar ekranda yazı küçülür.
 */
@Composable
fun HomeTopBar(actions: @Composable RowScope.() -> Unit) {
    val version = BuildConfig.VERSION_NAME
    val label = stringResource(R.string.home_version, version)
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val narrow = maxWidth < 380.dp
        val logo = if (narrow) 40.dp else 46.dp
        Row(
            Modifier.fillMaxWidth().heightIn(min = 56.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Görselin saydam kenarı: çizim kutudan %21 büyük açılır (Mac `NinoLogo.artworkBleed`).
            Box(Modifier.size(logo), contentAlignment = Alignment.Center) {
                Image(painterResource(R.drawable.nino_logo), null, Modifier.requiredSize(logo * 1.21f))
            }
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text("Nino", fontSize = if (narrow) 21.sp else 24.sp, lineHeight = if (narrow) 23.sp else 26.sp,
                    fontWeight = FontWeight.Bold, color = HomeDark.Text, maxLines = 1)
                Text("GAME TRANSLATOR", fontSize = 8.sp, lineHeight = 10.sp, fontWeight = FontWeight.SemiBold,
                    letterSpacing = if (narrow) 1.6.sp else 2.2.sp, color = HomeDark.TextSecondary, maxLines = 1, softWrap = false)
                Text(
                    HomeStripText.shortVersion(version),
                    Modifier.padding(top = 2.dp).clip(CircleShape).background(HomeDark.TextSecondary.copy(alpha = 0.12f))
                        .padding(horizontal = 7.dp, vertical = 1.dp)
                        .semantics { contentDescription = label },
                    fontSize = 10.sp, lineHeight = 12.sp, fontWeight = FontWeight.Bold, color = HomeDark.TextSecondary,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(if (narrow) 6.dp else 10.dp),
                verticalAlignment = Alignment.CenterVertically, content = actions)
        }
    }
}

/** Başlıktaki yuvarlak cam düğme (Mac `NinoRoundIconButton`, koyu). */
@Composable
fun HomeRoundButton(icon: ImageVector, label: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    NinoIconButton(icon, label, onClick, modifier, size = 40.dp, iconSize = 19.dp, tint = HomeDark.Text,
        background = HomeDark.GlassFill, border = HomeDark.GlassEdge)
}

/** Durum noktasının rengi. */
private fun StripTone.color(): Color = HomeDark.tone(this)

/**
 * Şeritteki durum öğesi (Mac §6.1): üstte 7'lik nokta ve yarı kalın ad, altında ikincil durum yazısı (noktanın
 * hizasından değil adın hizasından başlar). Üç öğe eşit sütunlarda durur; uzun yazı yalnız kendi sütununda "…" ile kısalır.
 */
@Composable
private fun StatusItem(tone: StripTone, title: String, value: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val pulse = tone == StripTone.BUSY && LocalAnimationsEnabled.current
    val alpha = if (pulse) {
        val t = rememberInfiniteTransition(label = "dot")
        val a by t.animateFloat(1f, 0.3f, infiniteRepeatable(tween(900), RepeatMode.Reverse), label = "a")
        a
    } else 1f
    val color = tone.color()
    Column(
        modifier.heightIn(min = 40.dp).clip(RoundedCornerShape(8.dp)).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 4.dp, vertical = 3.dp),
        verticalArrangement = Arrangement.Center,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Canvas(Modifier.size(7.dp).graphicsLayer { this.alpha = alpha }) { drawCircle(color) }
            Spacer(Modifier.width(6.dp))
            Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = HomeDark.Text, maxLines = 1,
                overflow = TextOverflow.Ellipsis)
        }
        Text(value, Modifier.padding(start = 13.dp), fontSize = 12.sp, lineHeight = 15.sp, color = HomeDark.TextSecondary,
            maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** Şeridin ortasındaki güncelleme durumuna dokunulunca yapılacaklar. */
class UpdateCenterActions(val onUpdate: () -> Unit, val onTvUpdate: () -> Unit, val onCheck: () -> Unit)

/**
 * Alt şerit (Mac §6; 4.5.5'te iPhone fotoğrafındaki dağınıklık üzerine yeniden düzenlendi): başta küçük robot (Nino'ya
 * Sor), yanında tek bir durum grubu: görüntü kaynağı, (altyazı TV'ye de gidiyorsa) TV ve çeviri; her biri nokta, ad ve
 * durum, eşit aralıklı ve aynı hizada. Güncelleme durumu küçük ikincil bir düğme: telefonda grubun altında, geniş
 * ekranda sonda. Öğeler kendi yerinde "…" ile kısalır, alta kaymaz; sağdan sola dillerde kenarlar yer değiştirir.
 */
@Composable
fun HomeStrip(
    model: HomeModel,
    update: UpdateCenterState,
    updateActions: UpdateCenterActions,
    onSource: () -> Unit,
    onTv: () -> Unit,
    onTranslation: () -> Unit,
    onRobot: () -> Unit = {},
    onStatusPlaced: (LayoutCoordinates) -> Unit = {},
    onTranslationPlaced: (LayoutCoordinates) -> Unit = {},
) {
    val live = model.live
    // Durum grubu: aynı hizada, eşit aralıklı. Çeviri kendi boyunda (en çok 110 dp), kalan yeri PS5 ve TV paylaşır;
    // dar ekranda her öğe kendi yazısını "…" ile kısaltır.
    val group: @Composable (Modifier) -> Unit = { mod ->
        Row(mod, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            val captureCard = model.videoSource == VideoSource.CAPTURE_CARD
            val title = when {
                live.demo -> stringResource(R.string.demo_name)
                captureCard -> stringResource(R.string.capture_card)
                else -> model.consoleLabel
            }
            val problem = live.sourceProblemKey
            val value = when (val v = HomeStripText.sourceValue(live.running, live.streaming || live.demo, model.paired,
                captureCard, model.sourceName, model.consoleLabel, problem)) {
                is SourceValue.Label -> stringResource(v.label.res)
                is SourceValue.Ready -> stringResource(R.string.home_source_ready, v.name)
            }
            StatusItem(HomeStripText.sourceTone(live.running, live.streaming || live.demo, model.paired, problem),
                title, value, onSource, Modifier.weight(1f, fill = false).onGloballyPositioned(onStatusPlaced))
            if (model.tvOutput) {
                val label = HomeStripText.tvLabel(model.tvSetUp, live.connectedTvs)
                val text = stringResource(label.res) + if (label == StripLabel.TV_SET_UP) " ›" else ""
                StatusItem(HomeStripText.tvTone(model.tvSetUp, live.running, live.connectedTvs), "TV", text, onTv,
                    Modifier.weight(1f, fill = false))
            }
            val tr = when (val v = HomeStripText.translationValue(live.game ?: live.packTitle, live.poolFirstGame,
                model.language, model.engine)) {
                is TranslationValue.PoolGame -> v.game
                is TranslationValue.EngineName -> v.name
                TranslationValue.Nino -> "Nino"
            }
            StatusItem(if (live.running) StripTone.GOOD else StripTone.READY, stringResource(R.string.home_translation), tr,
                onTranslation, Modifier.widthIn(max = 110.dp).onGloballyPositioned(onTranslationPlaced))
        }
    }
    // iPhone'daki gibi tek yuvarlak köşeli kart: başta robot, ortada durum grubu, sonda küçük yuvarlak güncelleme düğmesi.
    val shape = RoundedCornerShape(22.dp)
    Row(
        Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 6.dp).clip(shape)
            .background(Color.White.copy(alpha = 0.06f)).border(1.dp, Color.White.copy(alpha = 0.10f), shape)
            .padding(start = 10.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RobotButton(onRobot, RobotLayout.HOME_SIZE.dp)
        Spacer(Modifier.width(10.dp))
        group(Modifier.weight(1f))
        Spacer(Modifier.width(6.dp))
        UpdateCenter(update, updateActions)
    }
}

/**
 * Güncelleme durumu (Mac §6.3) iPhone'daki gibi küçük yuvarlak düğme; durum simgeyle gösterilir, yazı ekran okuyucuya
 * gider: güncel → yenile simgesi; bakılıyor → dönen yenile; indiriliyor → indirme simgesi; yeni uygulama ya da TV
 * sürümü → vurgulu indirme/TV simgesi (dokununca günceller).
 */
@Composable
private fun UpdateCenter(state: UpdateCenterState, actions: UpdateCenterActions) {
    when (state) {
        is UpdateCenterState.NewVersion -> UpdateButton(Icons.Filled.ArrowCircleDown,
            stringResource(R.string.home_update_new_version, state.version), actions.onUpdate, accent = true)
        UpdateCenterState.TvNew -> UpdateButton(Icons.Filled.Tv, stringResource(R.string.home_update_tv_new), actions.onTvUpdate, accent = true)
        is UpdateCenterState.Downloading ->
            UpdateButton(Icons.Filled.ArrowCircleDown, stringResource(R.string.home_update_downloading, state.version), null)
        UpdateCenterState.Checking -> UpdateButton(Icons.Filled.Refresh, stringResource(R.string.home_update_checking), null, spinning = true)
        UpdateCenterState.UpToDate -> UpdateButton(Icons.Filled.Refresh, stringResource(R.string.home_update_up_to_date), actions.onCheck)
        UpdateCenterState.AllUpToDate -> UpdateButton(Icons.Filled.Refresh, stringResource(R.string.home_update_all_up_to_date), actions.onCheck)
        UpdateCenterState.Check -> UpdateButton(Icons.Filled.Refresh, stringResource(R.string.home_update_check), actions.onCheck)
    }
}

@Composable
private fun UpdateButton(icon: ImageVector, label: String, onClick: (() -> Unit)?, accent: Boolean = false, spinning: Boolean = false) {
    val rotation = if (spinning && LocalAnimationsEnabled.current) {
        val t = rememberInfiniteTransition(label = "spin")
        val r by t.animateFloat(0f, 360f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "r")
        r
    } else 0f
    Box(
        Modifier.size(44.dp).clip(CircleShape)
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(34.dp).clip(CircleShape).background(if (accent) HomeDark.Accent else HomeDark.TextSecondary.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center) {
            Icon(icon, null, Modifier.size(17.dp).graphicsLayer { rotationZ = rotation },
                tint = if (accent) Color.White else HomeDark.TextSecondary)
        }
    }
}

/** Cam tuşun altındaki açıklama (Mac §5.1, `home.switch.description`); çeviri kapalıyken. */
@Composable
fun SwitchDescription(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(stringResource(R.string.home_switch_description), Modifier.widthIn(max = 420.dp), fontSize = 14.sp, lineHeight = 20.sp,
            color = HomeDark.TextSecondary, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
    }
}

/** "PS5'siz Deneyin" düğmesi (§7.4.2). */
@Composable
fun DemoTryButton(onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        IconTextButton(Icons.Filled.AutoAwesome, stringResource(R.string.demo_try), onClick, color = HomeDark.AccentText)
    }
}

/** Döndürme ipucu (§7.4.3). */
@Composable
fun RotateHint(modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Filled.ScreenRotation, null, Modifier.size(18.dp), tint = HomeDark.TextSecondary)
        Spacer(Modifier.width(8.dp))
        Text(stringResource(R.string.home_rotate_hint), fontSize = 14.sp, color = HomeDark.TextSecondary)
    }
}

/** Salon'daki "Tam Ekran" hapı (§7.2 madde 5). */
@Composable
fun FullScreenPill(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(50)
    Row(
        modifier.heightIn(min = 36.dp).clip(shape).background(HomeDark.GlassFill).border(1.dp, HomeDark.GlassEdge, shape)
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 12.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Filled.OpenInFull, null, Modifier.size(16.dp), tint = HomeDark.AccentText)
        Spacer(Modifier.width(6.dp))
        Text(stringResource(R.string.home_full_screen), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = HomeDark.Text)
    }
}

/** Ana ekrandaki uyarı (Mac `WarningCard`, koyu cam): uyarı simgesi ve turuncu yazı. */
@Composable
fun HomeWarning(text: String, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(HomeDark.GlassFill).border(1.dp, HomeDark.GlassEdge, shape)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Filled.Warning, null, Modifier.size(20.dp), tint = HomeDark.Warning)
        Spacer(Modifier.width(10.dp))
        Text(text, Modifier.weight(1f), fontSize = 14.sp, lineHeight = 19.sp, fontWeight = FontWeight.SemiBold, color = HomeDark.Warning)
    }
}
