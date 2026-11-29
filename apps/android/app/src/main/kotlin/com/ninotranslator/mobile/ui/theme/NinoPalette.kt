// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.theme

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.core.view.WindowCompat

/**
 * Renk takımı. Açık takım [NinoColors] ile aynıdır; koyu takım Mac'in koyu temasıdır (Ayarlar ve alt sayfaları).
 * Bileşenler renkleri [ninoColors] ile okur; böylece aynı bileşen koyu kapsamın içinde koyu çizilir.
 */
@Immutable
data class NinoPalette(
    val dark: Boolean,
    val Background: Color,
    val Surface: Color,
    val Surface2: Color,
    val Raised: Color,
    val Border: Color,
    val BorderStrong: Color,
    val Ink: Color,
    val InkSecondary: Color,
    val Accent: Color,
    val AccentLight: Color,
    val AccentText: Color,
    val Navy: Color,
    val AccentSoft: Color,
    val PackDark: Color,
    val PackSoft: Color,
    val Success: Color,
    val Warning: Color,
    val Danger: Color,
    val DangerBackground: Color,
    val StageTop: Color,
    val StageBottom: Color,
    val LiveGreen: Color,
    val FlagRed: Color,
    val FlagRedDark: Color,
    /** Birincil düğme degradesi: üst ve alt. */
    val PrimaryTop: Color,
    val PrimaryBottom: Color,
    /** Karo gölgesinin rengi; koyu takımda gölge yok. */
    val TileShadow: Color,
    val ScreenTop: Color,
    val ScreenBottom: Color,
    /** Zemindeki iki yumuşak ışık: sol üst mavi, sağ alt lacivert. */
    val GlowTop: Color,
    val GlowBottom: Color,
    val SubtitleYellow: Color,
)

object NinoPalettes {
    val Light = NinoPalette(
        dark = false,
        Background = NinoColors.Background,
        Surface = NinoColors.Surface,
        Surface2 = NinoColors.Surface2,
        Raised = NinoColors.Raised,
        Border = NinoColors.Border,
        BorderStrong = NinoColors.BorderStrong,
        Ink = NinoColors.Ink,
        InkSecondary = NinoColors.InkSecondary,
        Accent = NinoColors.Accent,
        AccentLight = NinoColors.AccentLight,
        AccentText = NinoColors.AccentText,
        Navy = NinoColors.Navy,
        AccentSoft = NinoColors.AccentSoft,
        PackDark = NinoColors.PackDark,
        PackSoft = NinoColors.PackSoft,
        Success = NinoColors.Success,
        Warning = NinoColors.Warning,
        Danger = NinoColors.Danger,
        DangerBackground = NinoColors.DangerBackground,
        StageTop = NinoColors.StageTop,
        StageBottom = NinoColors.StageBottom,
        LiveGreen = NinoColors.LiveGreen,
        FlagRed = NinoColors.FlagRed,
        FlagRedDark = NinoColors.FlagRedDark,
        PrimaryTop = NinoColors.PrimaryTop,
        PrimaryBottom = NinoColors.Ink,
        TileShadow = NinoColors.PackDark.copy(alpha = 0.10f),
        ScreenTop = NinoColors.ScreenTop,
        ScreenBottom = NinoColors.ScreenBottom,
        GlowTop = NinoColors.Accent.copy(alpha = 0.22f),
        GlowBottom = NinoColors.PackDark.copy(alpha = 0.16f),
        SubtitleYellow = NinoColors.SubtitleYellow,
    )

    /** Mac'in koyu teması (NinoColor koyu değerleri, cam yüzey, pencere zemini). */
    val Dark = NinoPalette(
        dark = true,
        Background = Color(0xFF050A1A),
        // Cam karo: lacivert dolgu, zemin altından seçilir.
        Surface = Color(0xFF1B2A57).copy(alpha = 0.62f),
        Surface2 = Color(0xFF16224A),
        Raised = Color(0xFF22325F),
        Border = Color.White.copy(alpha = 0.12f),
        BorderStrong = Color(0xFF2A3A68),
        Ink = Color(0xFFF2F5FB),
        InkSecondary = Color(0xFF9DA9C6),
        Accent = Color(0xFF2D8CFF),
        AccentLight = Color(0xFF5AA6FF),
        AccentText = Color(0xFF7DB8FF),
        Navy = Color(0xFF003085),
        AccentSoft = Color(0xFF132A55),
        PackDark = Color(0xFF9FC2FF),
        PackSoft = Color(0xFF1A2A50),
        Success = Color(0xFF5FD39A),
        Warning = Color(0xFFF5AE62),
        Danger = Color(0xFFFF8A80),
        DangerBackground = Color(0xFF3A1E24),
        StageTop = NinoColors.StageTop,
        StageBottom = NinoColors.StageBottom,
        LiveGreen = NinoColors.LiveGreen,
        FlagRed = NinoColors.FlagRed,
        FlagRedDark = NinoColors.FlagRedDark,
        PrimaryTop = Color(0xFF2D8CFF),
        PrimaryBottom = Color(0xFF003085),
        TileShadow = Color.Transparent,
        ScreenTop = Color(0xFF050A1A),
        ScreenBottom = Color(0xFF0A1738),
        GlowTop = Color(0xFF0070D1).copy(alpha = 0.35f),
        GlowBottom = Color(0xFF00215C).copy(alpha = 0.55f),
        SubtitleYellow = NinoColors.SubtitleYellow,
    )
}

/** Geçerli renk takımı (öntanımlı açık). */
val LocalNinoPalette = staticCompositionLocalOf { NinoPalettes.Light }

/** Bileşenlerin okuduğu renk takımı. */
val ninoColors: NinoPalette
    @Composable @ReadOnlyComposable get() = LocalNinoPalette.current

/**
 * Koyu kapsam (Mac'teki Ayarlar gibi): içindeki Nino bileşenleri, Material bileşenleri (iletişim kutusu, menü) ve
 * yazılar koyu temada çizilir. Durum çubuğu simgelerini NinoApp ayarlar (geçiş bitince).
 */
@Composable
fun NinoDarkScope(content: @Composable () -> Unit) {
    val p = NinoPalettes.Dark
    val scheme = darkColorScheme(
        primary = p.Accent,
        onPrimary = Color.White,
        secondary = p.AccentText,
        background = p.Background,
        onBackground = p.Ink,
        surface = Color(0xFF111B3A),
        onSurface = p.Ink,
        surfaceVariant = p.Surface2,
        onSurfaceVariant = p.InkSecondary,
        surfaceContainer = Color(0xFF111B3A),
        surfaceContainerHigh = Color(0xFF16224A),
        surfaceContainerHighest = Color(0xFF1B2A57),
        outline = p.BorderStrong,
        outlineVariant = p.BorderStrong,
        error = p.Danger,
    )
    MaterialTheme(colorScheme = scheme, typography = MaterialTheme.typography) {
        CompositionLocalProvider(LocalNinoPalette provides p, LocalContentColor provides p.Ink, content = content)
    }
}

/** Durum ve gezinme çubuğu simgelerinin rengi: [lightIcons] false = koyu zeminde açık simgeler. */
fun setSystemBarIcons(view: android.view.View, lightIcons: Boolean) {
    if (view.isInEditMode) return
    val window = view.context.findActivity()?.window ?: return
    WindowCompat.getInsetsController(window, view).apply {
        isAppearanceLightStatusBars = lightIcons
        isAppearanceLightNavigationBars = lightIcons
    }
}

private fun Context.findActivity(): Activity? {
    var c: Context? = this
    while (c is ContextWrapper) {
        if (c is Activity) return c
        c = c.baseContext
    }
    return null
}
