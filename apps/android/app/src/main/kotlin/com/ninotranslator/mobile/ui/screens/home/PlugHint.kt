// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import android.content.Context
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.ui.theme.LocalAnimationsEnabled
import kotlinx.coroutines.delay
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** "Fiş bir kez kullanıldı" bayrağının yeri (uygulamada küçük ayrı tercih dosyası, testlerde bellek). */
interface PlugHintFlag {
    var learned: Boolean
}

/**
 * Fiş balonunun ekrandaki durumu (Mac `HomeUIState` fiş bölümü): kurallar [PlugHintVisibility]'de, saat dışarıdan.
 * [flag] yoksa bayrak kullanılmış sayılır (balon soluk başlar).
 */
class PlugHintState(private val flag: PlugHintFlag?, private val clock: () -> Long = System::currentTimeMillis) {
    private val rules = PlugHintVisibility(flag?.learned ?: true)
    var visible by mutableStateOf(rules.isVisible(clock())); private set
    /** Görünürlüğün kendiliğinden değişeceği an (zamanlayıcı bunu bekler). */
    var nextChangeMs by mutableStateOf<Long?>(null); private set

    /** Parmak prize, fişe ya da balona değdi/kalktı (Mac'te fare üstüne gelme). */
    fun touch(inside: Boolean) { rules.touchChanged(inside, clock()); refresh() }

    /** Fiş takıldı ya da çıkarıldı (dokunma, sürükleme). */
    fun plugUsed() {
        val was = rules.learned
        rules.plugUsed(clock())
        if (!was) flag?.learned = true
        refresh()
    }

    /** Görünürlüğü saate göre yeniden hesaplar (zamanlayıcı da çağırır). */
    fun refresh() {
        val now = clock()
        visible = rules.isVisible(now)
        nextChangeMs = rules.nextChange(now)
    }
}

private class PrefsPlugHintFlag(context: Context) : PlugHintFlag {
    private val prefs = context.getSharedPreferences(PlugHintVisibility.PREFS, Context.MODE_PRIVATE)
    override var learned: Boolean
        get() = prefs.getBoolean(PlugHintVisibility.LEARNED_KEY, false)
        set(value) { prefs.edit().putBoolean(PlugHintVisibility.LEARNED_KEY, value).apply() }
}

/** Uygulamanın fiş balonu durumu; zamanlayıcı görünürlüğü süresi dolunca günceller. */
@Composable
fun rememberPlugHintState(): PlugHintState {
    val context = LocalContext.current.applicationContext
    val state = remember { PlugHintState(PrefsPlugHintFlag(context)) }
    val next = state.nextChangeMs
    LaunchedEffect(next) {
        if (next == null) return@LaunchedEffect
        delay((next - System.currentTimeMillis()).coerceAtLeast(0) + 20)
        state.refresh()
    }
    return state
}

/**
 * Fiş balonu (Mac §4.9): prizin hemen üstünde kısa yazılı küçük balon ve prizi gösteren ok. Ok ucu [tipX], [tipY]
 * (sahne pikseli) noktasındadır; balon sahnenin sağ kenarına yaslanır, dar telefonda TV'nin sağ ucunun üstüne taşar.
 * Normalde soluktur; görünürlük [visible]'dan, opaklık geçişi Mac'teki sürelerle.
 */
@Composable
fun PlugHintBubble(
    text: String,
    visible: Boolean,
    tipX: Float,
    tipY: Float,
    onTouch: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val animations = LocalAnimationsEnabled.current
    val alpha by animateFloatAsState(
        if (visible) 1f else PlugHintVisibility.FADED_ALPHA,
        if (animations) tween(if (visible) PlugHintVisibility.FADE_IN_MS else PlugHintVisibility.FADE_OUT_MS) else tween(0),
        label = "hint",
    )
    val shape = RoundedCornerShape(12.dp)
    Layout(
        content = {
            Text(
                text,
                Modifier.clip(shape).background(HomeDark.Raised).border(1.dp, HomeDark.GlassEdge, shape)
                    .pointerInput(Unit) {
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false)
                            onTouch(true)
                            waitForUpOrCancellation()
                            onTouch(false)
                        }
                    }
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                fontSize = 13.sp, lineHeight = 16.sp, color = HomeDark.Text, textAlign = TextAlign.Center, maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Icon(Icons.Filled.ArrowDownward, null, Modifier.size(16.dp), tint = HomeDark.Accent)
        },
        modifier = modifier.graphicsLayer { this.alpha = alpha }.clearAndSetSemantics { },
    ) { measurables, constraints ->
        val edge = 4.dp.roundToPx()
        val gap = 2.dp.roundToPx()
        val maxW = min(220.dp.roundToPx(), constraints.maxWidth - 2 * edge).coerceAtLeast(0)
        val bubble = measurables[0].measure(Constraints(maxWidth = maxW))
        val arrow = measurables[1].measure(Constraints())
        layout(constraints.maxWidth, constraints.maxHeight) {
            val arrowY = (tipY - arrow.height).roundToInt()
            // Balon okun üstünde, sağa yaslı; ok ucunu (prizi) en az 24 dp sağında bırakmaz.
            val right = min(constraints.maxWidth - edge, max((tipX + 24.dp.toPx()).roundToInt(), bubble.width + edge))
            val x = (right - bubble.width).coerceAtLeast(edge)
            val y = (arrowY - gap - bubble.height).coerceAtLeast(0)
            bubble.place(x, y)
            arrow.place((tipX - arrow.width / 2f).roundToInt(), arrowY)
        }
    }
}

