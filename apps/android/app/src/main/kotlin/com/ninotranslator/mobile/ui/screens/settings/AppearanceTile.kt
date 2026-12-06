// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.data.TextColor
import com.ninotranslator.mobile.data.TvPlacement
import com.ninotranslator.mobile.service.TranslationControl
import com.ninotranslator.mobile.data.SubtitleFont
import com.ninotranslator.mobile.ui.components.NinoIconButton
import com.ninotranslator.mobile.ui.components.NinoSlider
import com.ninotranslator.mobile.ui.components.NinoSwitch
import com.ninotranslator.mobile.ui.components.NinoTile
import com.ninotranslator.mobile.ui.components.StatusDot
import com.ninotranslator.mobile.ui.components.TileLabel
import com.ninotranslator.mobile.ui.screens.SmallNote
import com.ninotranslator.mobile.ui.theme.NinoColors
import com.ninotranslator.mobile.ui.theme.ninoColors
import com.ninotranslator.mobile.ui.theme.NinoType
import com.ninotranslator.mobile.ui.theme.SubtitleFonts
import kotlin.math.roundToInt

/**
 * Altyazının görünüşü: önizleme; yazı boyu (otomatik + kaydırıcı), arka planın koyuluğu, yazı rengi (beyaz/sarı),
 * konuşanın adı, hızlı diyaloglarda eski satırları yukarıda tutma. Renk ve yığma 4.5.4'te geri geldi (kullanıcılar
 * istedi). Yazı tipi, yerleşim ve Nino işareti arayüzde yok; kayıtlı değerleri çalışır.
 */
@Composable
fun AppearanceTile() {
    val context = LocalContext.current
    val s = Nino.settings
    val rev by s.revision.collectAsState()
    val auto = remember(rev) { s.tvAutoSize }
    val savedScale = remember(rev) { s.subtitleScale }
    var scale by remember(savedScale) { mutableFloatStateOf(savedScale.toFloat()) }
    // Örtsün (öntanımlı) yerleşimde İngilizce satırın üstüne binilir: koyuluk %60'ın altına inmez (Mac'te de böyle).
    val cover = remember(rev) { s.tvPlacement == TvPlacement.COVER }
    val savedBg = remember(rev) { s.effectiveTvBackground }
    var bg by remember(savedBg) { mutableFloatStateOf(savedBg.toFloat()) }
    val speaker = remember(rev) { s.showSpeakerNames }
    val color = remember(rev) { s.textColor }
    val stack = remember(rev) { s.stackPrevious }
    fun test() { TranslationControl.sendTestSubtitle(context, context.getString(R.string.test_subtitle_text)) }

    SubtitlePreview(scale.roundToInt(), bg.roundToInt(), color)
    NinoTile {
        LabeledSwitch(stringResource(R.string.set_style_auto_size), auto) { s.tvAutoSize = it }
        Text(stringResource(R.string.set_style_size), style = NinoType.Headline)
        // Mac'teki gibi kaydırıcı otomatik boyu kapatmaz; oyuna göre bulunan boyu büyütüp küçültür.
        NinoSlider(scale, { scale = it }, valueRange = 40f..160f, steps = 11,
            onValueChangeFinished = { s.subtitleScale = (scale / 10f).roundToInt() * 10; test() })
        SliderEnds(stringResource(R.string.set_style_size_small), stringResource(R.string.set_style_size_large))
        if (auto) SmallNote(stringResource(R.string.set_style_auto_size_hint))
        HorizontalDivider(color = ninoColors.BorderStrong)
        Text(stringResource(R.string.set_style_background), style = NinoType.Headline)
        NinoSlider(bg, { bg = it }, valueRange = if (cover) 60f..100f else 0f..100f, steps = if (cover) 7 else 19,
            onValueChangeFinished = { s.tvBackground = (bg / 5f).roundToInt() * 5; test() })
        SliderEnds(stringResource(if (cover) R.string.set_style_background_light else R.string.set_style_background_none),
            stringResource(R.string.set_style_background_solid))
        HorizontalDivider(color = ninoColors.BorderStrong)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(stringResource(R.string.settings_color), Modifier.weight(1f), style = NinoType.Headline)
            ColorSwatch(Color.White, color == TextColor.WHITE) { s.textColor = TextColor.WHITE; test() }
            ColorSwatch(NinoColors.SubtitleYellow, color == TextColor.YELLOW) { s.textColor = TextColor.YELLOW; test() }
        }
        HorizontalDivider(color = ninoColors.BorderStrong)
        LabeledSwitch(stringResource(R.string.set_style_speaker), speaker) { s.showSpeakerNames = it }
        SmallNote(stringResource(R.string.set_style_speaker_hint))
        HorizontalDivider(color = ninoColors.BorderStrong)
        LabeledSwitch(stringResource(R.string.settings_stack_previous), stack) { s.stackPrevious = it; test() }
        HorizontalDivider(color = ninoColors.BorderStrong)
        // Altyazı yazı tipi (Arapça yazı tipleri dahil): her seçenek kendi yazısıyla görünür.
        TileLabel(stringResource(R.string.set_font_title))
        var font by remember(rev) { mutableStateOf(s.subtitleFont) }
        SubtitleFont.entries.forEach { f ->
            Row(Modifier.fillMaxWidth().clickable(role = Role.RadioButton) { font = f; s.subtitleFont = f; test() },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(stringResource(fontLabel(f)), Modifier.weight(1f), fontSize = 15.sp,
                    fontFamily = SubtitleFonts.family(context.assets, f), color = ninoColors.Ink)
                StatusDot(if (font == f) ninoColors.Accent else ninoColors.BorderStrong)
            }
        }
        HorizontalDivider(color = ninoColors.BorderStrong)
        // "Ekranı çevir" yazıları kaç saniye ekranda kalsın (0 = otomatik).
        var hold by remember(rev) { mutableStateOf(s.screenHoldSeconds) }
        Text(stringResource(R.string.set_screen_hold), style = NinoType.Headline)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            NinoIconButton(Icons.Filled.Remove, stringResource(R.string.set_style_size_small), {
                hold = if (hold <= 10) 0 else hold - 5; s.screenHoldSeconds = hold
            })
            Text(if (hold == 0) stringResource(R.string.set_screen_hold_auto) else "$hold s", style = NinoType.Body)
            NinoIconButton(Icons.Filled.Add, stringResource(R.string.set_style_size_large), {
                hold = if (hold == 0) 10 else minOf(300, hold + 5); s.screenHoldSeconds = hold
            })
        }
    }
}

/** Yazı tipi seçeneğinin adı (çevrilmesin: yazı tiplerinin kendi adları). */
private fun fontLabel(f: SubtitleFont): Int = when (f) {
    SubtitleFont.CONDENSED -> R.string.font_condensed
    SubtitleFont.MODERN -> R.string.font_modern
    SubtitleFont.ROUNDED -> R.string.font_rounded
    SubtitleFont.SYSTEM -> R.string.font_system
    SubtitleFont.TAJAWAL -> R.string.font_tajawal
    SubtitleFont.ALMARAI -> R.string.font_almarai
    SubtitleFont.AMIRI -> R.string.font_amiri
    SubtitleFont.IBM_PLEX_AR -> R.string.font_ibm_plex_ar
    SubtitleFont.SCHEHEREZADE -> R.string.font_scheherazade
}

/** Koyu oyun sahnesi üstünde örnek çeviri: seçilen boy ve arka plan koyuluğuyla. */
@Composable
private fun SubtitlePreview(scale: Int, background: Int, textColor: TextColor) {
    Box(
        Modifier.fillMaxWidth().height(170.dp).clip(RoundedCornerShape(16.dp))
            .background(Brush.linearGradient(listOf(Color(0xFF1A2447), Color(0xFF3D2438), Color(0xFF0F1424)))),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Text(
            stringResource(R.string.settings_preview),
            Modifier.padding(bottom = 14.dp, start = 12.dp, end = 12.dp).clip(RoundedCornerShape(6.dp))
                .background(Color.Black.copy(alpha = background / 100f)).padding(horizontal = 10.dp, vertical = 4.dp),
            color = if (textColor == TextColor.YELLOW) NinoColors.SubtitleYellow else Color.White, fontSize = (20 * scale / 100f).sp, lineHeight = (26 * scale / 100f).sp,
            fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun ColorSwatch(fill: Color, selected: Boolean, onClick: () -> Unit) {
    Box(
        Modifier.size(32.dp).clip(CircleShape).background(fill)
            .border(2.dp, if (selected) ninoColors.Accent else ninoColors.BorderStrong, CircleShape)
            .semantics { this.selected = selected }
            .clickable(role = Role.RadioButton, onClick = onClick),
    )
}

@Composable
private fun SliderEnds(min: String, max: String) {
    Row(Modifier.fillMaxWidth()) {
        Text(min, Modifier.weight(1f), fontSize = 12.sp, color = ninoColors.InkSecondary)
        Text(max, fontSize = 12.sp, color = ninoColors.InkSecondary)
    }
}

@Composable
internal fun LabeledSwitch(text: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(role = Role.Switch) { onChange(!checked) }, verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f).padding(end = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(text, style = NinoType.Headline)
        }
        NinoSwitch(checked, onChange)
    }
}
