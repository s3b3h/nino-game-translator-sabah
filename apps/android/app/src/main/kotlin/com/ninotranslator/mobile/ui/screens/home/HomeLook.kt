// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import com.ninotranslator.mobile.ui.theme.LocalAnimationsEnabled
import com.ninotranslator.mobile.ui.theme.NinoPalettes
import com.ninotranslator.mobile.ui.theme.setSystemBarIcons

/**
 * Ana ekranın koyu görünümü: renkler uygulamanın tek koyu takımından ([NinoPalettes.Dark], Mac `NinoColor` koyu
 * değerleri). Burada yalnız ana ekrana özgü cam dolgusu ve kısa adlar durur.
 */
internal object HomeDark {
    private val P = NinoPalettes.Dark
    val Text = P.Ink
    val TextSecondary = P.InkSecondary
    val Accent = P.Accent
    val AccentText = P.AccentText
    val Warning = P.Warning
    /** Cam yüzeyin 1 dp kenarı (beyaz %12). */
    val GlassEdge = P.Border
    /** Cam yüzeyin dolgusu; Android'de buzlu cam olmadığı için Mac'tekinden biraz daha koyu. */
    val GlassFill = Color(0xFF0F1A38).copy(alpha = 0.78f)
    /** Balon gibi üstte duran küçük yüzeyler. */
    val Raised = P.Surface2.copy(alpha = 0.92f)
    val BackgroundTop = P.ScreenTop
    val BackgroundBottom = P.ScreenBottom

    /** Durum noktasının rengi (Mac `NinoStatusTone`, koyu tema). */
    fun tone(tone: StripTone): Color = when (tone) {
        StripTone.IDLE -> TextSecondary
        StripTone.READY, StripTone.BUSY -> Accent
        StripTone.WARNING -> Warning
        StripTone.GOOD -> P.LiveGreen
    }

    /** Zemindeki iki ışık (saydamlıkları takımda). */
    val GlowBlue = P.GlowTop
    val GlowNavy = P.GlowBottom
}

/**
 * Pencere zemini (Mac `NinoWindowBackground`, koyu): sol üstten sağ alta degrade ve iki yumuşak ışık. [drift] 0–1
 * arası; ışıklar 9 sn'de bir gidip gelir.
 */
internal fun Modifier.homeBackground(drift: State<Float>): Modifier = this
    .background(Brush.linearGradient(listOf(HomeDark.BackgroundTop, HomeDark.BackgroundBottom)))
    .drawBehind {
        val c = Offset(size.width / 2f, size.height / 2f)
        val d = drift.value
        val k = density
        val blue = c + Offset((-200f - 60f * d) * k, (-170f - 50f * d) * k)
        val navy = c + Offset((240f + 60f * d) * k, (210f + 50f * d) * k)
        drawCircle(Brush.radialGradient(listOf(HomeDark.GlowBlue, Color.Transparent), blue, 380f * k), 380f * k, blue)
        drawCircle(Brush.radialGradient(listOf(HomeDark.GlowNavy, Color.Transparent), navy, 440f * k), 440f * k, navy)
    }

/** Zemin ışıklarının kayması (canlandırma kapalıysa sabit). */
@Composable
internal fun rememberBackgroundDrift(): State<Float> {
    if (!LocalAnimationsEnabled.current) return remember { mutableFloatStateOf(0.5f) }
    val t = rememberInfiniteTransition(label = "drift")
    return t.animateFloat(0f, 1f, infiniteRepeatable(tween(9_000, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "d")
}

/**
 * Ana ekran açılınca durum ve gezinme çubuğu simgeleri açık renk olur (koyu zemin). Öteki ekranlara geçişte simgeleri
 * NinoApp ayarlar.
 */
@Composable
internal fun LightSystemBarIcons() {
    val view = LocalView.current
    DisposableEffect(view) {
        setSystemBarIcons(view, lightIcons = false)
        onDispose { }
    }
}

/**
 * Ana ekranın yerleşim ölçüleri (dp). Arayüzden bağımsız, testlerle sınanır: dar telefonda (360 dp) hiçbir şey taşmaz,
 * tablette sahne aşırı büyümez.
 */
object HomeLayout {
    /** Ana ekranın en geniş içeriği (tablette ortalanır). */
    const val MAX_CONTENT_WIDTH = 920f
    /** Alt şerit bu genişlikten itibaren Mac gibi tek satırdır. */
    const val WIDE_STRIP = 600f
    /** Dar ekranda yan boşluk; sahne kenara biraz daha yaklaşır. */
    fun sidePadding(screenWidth: Float): Float = if (screenWidth < 400f) 16f else 20f

    /** Salon tuvali (görsel pikseli) ve sağdaki fiş payı. */
    const val CANVAS_WIDTH = 1672f
    const val CANVAS_HEIGHT = 941f
    const val CANVAS_MARGIN = 40f

    /**
     * Sahnenin genişliği: içerik genişliği, ama sahne yüksekliği [maxHeight]'ı aşmayacak kadar (yatay tablet).
     * En az 240 dp (yine de genişliği aşmaz).
     */
    fun sceneWidth(contentWidth: Float, maxHeight: Float): Float {
        val byHeight = maxHeight * (CANVAS_WIDTH + CANVAS_MARGIN) / CANVAS_HEIGHT
        return minOf(contentWidth, maxOf(240f, byHeight))
    }

    /** Görsel pikselinden ekran pikseline ölçek. */
    fun scale(sceneWidthPx: Float): Float = sceneWidthPx / (CANVAS_WIDTH + CANVAS_MARGIN)

    /**
     * Sehpanın ortasını sahnenin ortasına getiren kayma (görsel pikseli; Mac `centeringShift`). Sağdaki fiş payı
     * sarkan fiş sağdan taşmasın diye en çok 60.
     */
    fun centeringShift(cabinetMidX: Float): Float =
        ((CANVAS_WIDTH + CANVAS_MARGIN) / 2f - cabinetMidX).coerceIn(0f, 60f)

    /**
     * TV içeriğinin çizildiği sanal genişlik (dp; Mac'te 588). Küçük TV'de daha dar seçilir ki CANLI, sayaç ve altyazı
     * telefonda okunur kalsın; tablette Mac oranına çıkar.
     */
    fun tvVirtualWidth(screenWidth: Float): Float = (screenWidth * 1.7f).coerceIn(360f, 588f)
}
