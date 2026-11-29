// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import android.content.Context
import android.content.res.AssetManager
import android.graphics.Typeface
import android.os.Build
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.ui.components.NinoTextField
import com.ninotranslator.mobile.ui.theme.NinoType
import com.ninotranslator.mobile.ui.theme.ninoColors
import java.io.File
import java.util.Locale
import kotlin.math.roundToInt

/** Tabelanın renkleri (TV ışıklarıyla aynı aile): soldan sağa pembe → mor → mavi; pembe ve mavi ışıma. */
private val SignColors = listOf(Color(0xFFFF6AD5), Color(0xFFC774FF), Color(0xFF45C2FF))
private val GlowPink = Color(255, 90, 210)
private val GlowBlue = Color(80, 170, 255)

/** Tabela yazı tipleri: Latin dar kalın (italik eğilir), Arapça Kufi (sistemde varsa). */
private object SignFonts {
    @Volatile private var latin: FontFamily? = null
    @Volatile private var kufi: FontFamily? = null

    fun latin(assets: AssetManager): FontFamily = latin ?: runCatching {
        FontFamily(Font("fonts/BarlowCondensed-Bold.ttf", assets, FontWeight.Bold))
    }.getOrDefault(FontFamily.SansSerif).also { latin = it }

    /** Sistemdeki Noto Kufi Arabic (kalın tercih); yoksa sistemin kalın yazısı. */
    fun kufi(): FontFamily = kufi ?: (findKufi()?.let { FontFamily(it) } ?: FontFamily.Default).also { kufi = it }

    private fun findKufi(): Typeface? = runCatching {
        val files = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            android.graphics.fonts.SystemFonts.getAvailableFonts().mapNotNull { it.file }
        } else {
            File("/system/fonts").listFiles()?.toList().orEmpty()
        }
        val kufi = files.filter { it.name.contains("Kufi", ignoreCase = true) }
        val pick = kufi.firstOrNull { it.name.contains("Bold", ignoreCase = true) } ?: kufi.firstOrNull()
        pick?.let { f ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Typeface.Builder(f).setWeight(700).build()
            else Typeface.createFromFile(f)
        }
    }.getOrNull()
}

/** Oyun odası tabelası: salon sahnesinin hemen üstünde, TV'nin ortasına hizalı tek satır neon yazı. */
@Composable
fun RoomSignBar(model: HomeModel, modifier: Modifier = Modifier) {
    val name = model.roomName ?: return
    val ui = Nino.settings.uiLanguageTag
    val region = Locale.getDefault().country
    val text = remember(name, ui, region) { RoomSign.text(name, RoomSign.uppercaseLocale(ui, region)) } ?: return
    val arabic = remember(name) { RoomSign.isArabic(RoomSign.clean(name)) }
    val context = LocalContext.current
    val family = remember(arabic) { if (arabic) SignFonts.kufi() else SignFonts.latin(context.assets) }
    // Fiş takılıyken tam parlak; çıkıkken %35 ve ışımasız (0,4 sn geçiş).
    val lit by animateFloatAsState(if (model.running) 1f else 0f, tween(400), label = "sign")
    val center = LivingRoomGeometry.tvCenterFraction(model.consoleKind)
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current

    BoxWithConstraints(modifier.fillMaxWidth().semantics { contentDescription = text }) {
        val sceneW = maxWidth.value
        val tvW = sceneW * LivingRoomGeometry.tvWidthFraction(model.consoleKind)
        // Yazı boyu TV genişliğinden; çok uzun adlarda TV'nin %80'ine sığacak kadar küçülür.
        val base = (tvW * if (arabic) 0.062f else 0.066f).coerceIn(14f, 64f)
        val style = signStyle(family, base.sp, arabic)
        val fontSize = remember(text, base, family) {
            val w = with(density) { measurer.measure(text, style).size.width.toDp().value }
            val limit = tvW * 0.8f
            if (w <= limit) base else (base * limit / w).coerceAtLeast(10f)
        }
        val k = fontSize / 64f
        val glowA = lit
        val shown = signStyle(family, fontSize.sp, arabic)
        Box(
            Modifier.fillMaxWidth().alpha(0.35f + 0.65f * lit)
                .layout { measurable, constraints ->
                    val p = measurable.measure(Constraints(maxWidth = constraints.maxWidth))
                    val x = (constraints.maxWidth * center - p.width / 2f).roundToInt().coerceIn(0, (constraints.maxWidth - p.width).coerceAtLeast(0))
                    layout(constraints.maxWidth, p.height) { p.place(x, 0) }
                },
        ) {
            // Önce geniş mavi ışıma, üstüne dar pembe ışıma; ikisinin de dolgusu aynı degrade.
            Box(Modifier.wrapContentWidth()) {
                Text(text, maxLines = 1, softWrap = false,
                    style = shown.copy(shadow = Shadow(GlowBlue.copy(alpha = 0.45f * glowA), Offset.Zero, 24f * k * density.density)))
                Text(text, maxLines = 1, softWrap = false,
                    style = shown.copy(shadow = Shadow(GlowPink.copy(alpha = 0.55f * glowA), Offset.Zero, 10f * k * density.density)))
            }
        }
    }
}

private fun signStyle(family: FontFamily, size: TextUnit, arabic: Boolean) = TextStyle(
    brush = Brush.horizontalGradient(SignColors),
    fontFamily = family,
    fontWeight = FontWeight.Bold,
    fontStyle = if (arabic) FontStyle.Normal else FontStyle.Italic,
    fontSize = size,
    lineHeight = size * 1.15f,
    letterSpacing = if (arabic) 0.sp else size * 0.04f,
    textAlign = TextAlign.Center,
)

/** Cihaz adından önerilen oda adı (Ayarlar › Genel › Cihaz adı). */
fun suggestedRoomName(context: Context): String = runCatching {
    val device = android.provider.Settings.Global.getString(context.contentResolver, android.provider.Settings.Global.DEVICE_NAME)
    RoomSign.suggestion(device, Build.MODEL)
}.getOrDefault("")

/** Ad sorusu (ilk kurulumda ya da güncellemeden sonraki ilk açılışta bir kez): alan + Kaydet + Atla. */
@Composable
fun RoomNameDialog(onDone: () -> Unit) {
    val context = LocalContext.current
    val settings = Nino.settings
    var name by rememberSaveable { mutableStateOf(RoomSign.limit(settings.roomName ?: suggestedRoomName(context))) }
    fun skip() { settings.roomNameAsked = true; onDone() }
    fun save() {
        val clean = RoomSign.clean(name)
        if (clean.isEmpty()) { skip(); return }
        settings.roomName = clean
        settings.roomSignOn = true
        settings.roomNameAsked = true
        onDone()
    }
    AlertDialog(
        onDismissRequest = {},
        containerColor = ninoColors.Surface2,
        title = { Text(stringResource(R.string.room_name_question), style = NinoType.Headline) },
        text = {
            Column {
                NinoTextField(name, { name = RoomSign.limit(it) }, stringResource(R.string.room_name))
                RoomSign.text(name, RoomSign.uppercaseLocale(settings.uiLanguageTag, Locale.getDefault().country))?.let {
                    Text(it, Modifier.fillMaxWidth(), style = NinoType.Caption, color = ninoColors.InkSecondary, maxLines = 1)
                }
            }
        },
        confirmButton = {
            TextButton(onClick = ::save, enabled = RoomSign.clean(name).isNotEmpty()) {
                Text(stringResource(R.string.save), style = NinoType.Headline, color = ninoColors.AccentText)
            }
        },
        dismissButton = {
            TextButton(onClick = ::skip) {
                Text(stringResource(R.string.skip), style = NinoType.Headline, color = ninoColors.InkSecondary)
            }
        },
    )
}
