// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import android.content.Context
import android.os.Build
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.BuildConfig
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.tv.TvUpdateNotice
import com.ninotranslator.mobile.tv.install.TvUpdateCardPhase
import com.ninotranslator.mobile.remoteplay.NetworkAddresses
import com.ninotranslator.mobile.ui.components.StatusText
import com.ninotranslator.mobile.ui.screens.SmallNote
import com.ninotranslator.mobile.ui.screens.tvinstall.installErrorText
import com.ninotranslator.mobile.ui.screens.tvinstall.stepText
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Icon
import androidx.compose.ui.platform.LocalContext
import com.ninotranslator.mobile.data.TvBrand
import com.ninotranslator.mobile.ui.components.GhostButton
import com.ninotranslator.mobile.ui.components.NinoIconButton
import com.ninotranslator.mobile.ui.components.NinoTile
import com.ninotranslator.mobile.ui.components.PrimaryButton
import com.ninotranslator.mobile.ui.theme.NinoColors
import com.ninotranslator.mobile.ui.theme.NinoDimens
import com.ninotranslator.mobile.ui.theme.NinoType

/** Tur adımı: vurgulanacak öğenin kökteki yeri (bilinmiyorsa null), başlık, açıklama. */
data class TourStep(val target: Rect?, val title: String, val body: String)

/**
 * Tanıtım turu (ekranlar-1 §7.5): siyah %70 karartma, öğenin çevresinde 6 dp paylı, 16 dp köşeli delik ve 2 dp mavi
 * kenar; kart öğe aşağıdaysa (üst kenarı 900 pikselden aşağı) üstte, değilse altta.
 */
@Composable
fun TourOverlay(steps: List<TourStep>, onFinish: () -> Unit) {
    var index by remember { mutableIntStateOf(0) }
    val step = steps[index.coerceIn(0, steps.lastIndex)]
    val last = index >= steps.lastIndex
    Box(
        Modifier.fillMaxSize()
            .clickable(remember { MutableInteractionSource() }, indication = null) {}
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawRect(Color.Black.copy(alpha = 0.7f))
            step.target?.let { r ->
                val pad = 6.dp.toPx()
                val corner = CornerRadius(16.dp.toPx())
                val tl = Offset(r.left - pad, r.top - pad)
                val sz = Size(r.width + pad * 2, r.height + pad * 2)
                drawRoundRect(Color.Transparent, tl, sz, corner, blendMode = BlendMode.Clear)
                drawRoundRect(NinoColors.Accent, tl, sz, corner, style = Stroke(2.dp.toPx()))
            }
        }
        val cardOnTop = (step.target?.top ?: 0f) > 900f
        Column(
            Modifier.align(if (cardOnTop) Alignment.TopCenter else Alignment.BottomCenter)
                .safeDrawingPadding().padding(20.dp).widthIn(max = NinoDimens.MaxContentWidth).fillMaxWidth()
                .clip(NinoDimens.TileShape).background(NinoColors.Surface2).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.tour_counter, index + 1, steps.size), fontSize = 13.sp, color = NinoColors.InkSecondary)
                Spacer(Modifier.weight(1f))
                GhostButton(stringResource(R.string.skip), onFinish)
            }
            Text(step.title, style = NinoType.Headline)
            Text(step.body, style = NinoType.Body, color = NinoColors.InkSecondary)
            PrimaryButton(stringResource(if (last) R.string.tour_done else R.string.next), onClick = {
                if (last) onFinish() else index++
            })
        }
    }
}
