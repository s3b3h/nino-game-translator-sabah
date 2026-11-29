// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.shell

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.ui.theme.LocalAnimationsEnabled
import com.ninotranslator.mobile.ui.theme.NinoColors
import kotlinx.coroutines.delay

/**
 * Robotun ve "çeviri başladı" balonunun yeri (dp; Mac `MainWindowView.robot`). Arayüzden bağımsız, testlerle sınanır.
 * Ana ekranda robot başlangıç kenarında (soldan sağa dilde sol alt, sağdan sola dilde sağ alt), alt şeridin hemen
 * üstünde; kurulum ekranlarında Mac gibi bitiş kenarında. Balon robotun iç yanında (ekranın ortasına doğru).
 */
object RobotLayout {
    /** Robot dairesinin çapı. */
    const val SIZE = 60f
    /** Ana ekranın alt şeridindeki robotun çapı (şeridin iki satırıyla aynı boyda). */
    const val HOME_SIZE = 44f
    /** Ekran kenarından uzaklık (Mac 24). */
    const val SIDE = 24f
    /** Robotla balon arası (Mac 12). */
    const val GAP = 12f
    /** Ana ekranda alt şeridin üstünde bırakılan boşluk. */
    const val ABOVE_STRIP = 12f
    /** Ana ekranın şeridin altında bıraktığı iç boşluk (HomeScreen sütunu). */
    const val STRIP_BOTTOM_PADDING = 4f
    /** Kurulum ekranlarında alttan uzaklık (alttaki düğmelerin üstü). */
    const val SETUP_BOTTOM = 92f
    /** Şerit ölçülmeden önceki tahmin (dar telefonda iki satırlık şerit). */
    const val DEFAULT_STRIP = 84f

    /** Robot ekranın solunda mı (mutlak). */
    fun onLeft(home: Boolean, rtl: Boolean): Boolean = if (home) !rtl else rtl

    /** Balon robotun sağında mı (mutlak): her zaman ekranın ortasına doğru. */
    fun bubbleOnRight(home: Boolean, rtl: Boolean): Boolean = onLeft(home, rtl)

    /** Robotun güvenli alanın altından uzaklığı. */
    fun bottom(home: Boolean, stripHeight: Float): Float =
        if (home) stripHeight + STRIP_BOTTOM_PADDING + ABOVE_STRIP else SETUP_BOTTOM

    /** Balonun robot tarafındaki kenara uzaklığı. */
    const val BUBBLE_INSET = SIDE + SIZE + GAP

    /** Balona kalan genişlik (öteki kenarda da [SIDE] boşluk). */
    fun bubbleRoom(screenWidth: Float): Float = screenWidth - BUBBLE_INSET - SIDE

    /** Ana ekranda kayan içeriğin altında robota bırakılan pay. */
    const val CONTENT_CLEARANCE = SIZE + ABOVE_STRIP + 4f
}

/** Robotun kaçındığı kenarlar: sistem çubukları ve kamera çentiği (klavye değil; açılınca robot yukarı zıplamaz). */
private val RobotInsets: WindowInsets
    @Composable get() = WindowInsets.systemBars.union(WindowInsets.displayCutout)

/**
 * Yüzen robot düğmesi (Nino'ya Sor): 60 dp beyaz cam daire, içinde 46 dp robot; yeri [RobotLayout]. 1,6 sn'de 3 dp
 * yüzer, 4,5 sn'de bir 150 ms göz kırpar. [bottomOffset] güvenli alanın altından.
 */
@Composable
fun BoxScope.FloatingRobot(onClick: () -> Unit, onLeft: Boolean, bottomOffset: Dp) {
    RobotButton(onClick, RobotLayout.SIZE.dp,
        Modifier.align(if (onLeft) AbsoluteAlignment.BottomLeft else AbsoluteAlignment.BottomRight).windowInsetsPadding(RobotInsets)
            .absolutePadding(left = if (onLeft) RobotLayout.SIDE.dp else 0.dp, right = if (onLeft) 0.dp else RobotLayout.SIDE.dp,
                bottom = bottomOffset))
}

/**
 * Robot düğmesinin kendisi (beyaz cam daire, içinde robot; yüzer ve göz kırpar). Yüzen robot ve ana ekranın alt
 * şeridindeki küçük robot bunu kullanır; iç robot dairenin %77'si.
 */
@Composable
fun RobotButton(onClick: () -> Unit, size: Dp, modifier: Modifier = Modifier) {
    val animations = LocalAnimationsEnabled.current
    val label = stringResource(R.string.assistant_title)
    val lift = if (animations) {
        val t = rememberInfiniteTransition(label = "bot")
        val v by t.animateFloat(0f, 1f, infiniteRepeatable(tween(800, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "lift")
        v
    } else 0f
    var blink by remember { mutableStateOf(false) }
    if (animations) {
        LaunchedEffect(Unit) {
            while (true) {
                delay(4_500)
                blink = true
                delay(150)
                blink = false
            }
        }
    }
    Box(
        modifier
            .size(size)
            .shadow(if (size < RobotLayout.SIZE.dp) 6.dp else 14.dp, CircleShape, ambientColor = NinoColors.PackDark.copy(alpha = 0.25f), spotColor = NinoColors.PackDark.copy(alpha = 0.3f))
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.94f))
            .border(1.dp, NinoColors.BorderStrong, CircleShape)
            .semantics { contentDescription = label }
            .clickable(role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Image(
            painterResource(if (blink) R.drawable.nino_bot_blink else R.drawable.nino_bot), null,
            Modifier.size(size * 0.77f).offset(y = (-3).dp * lift * (size / RobotLayout.SIZE.dp)),
        )
    }
}

/** "Çeviri başladı" balonunun süresi (§5.2). */
const val STARTED_NOTICE_MS = 7_000L

/**
 * "Çeviri başladı" balonu (§5.2). [startedAtMs]'den 7 sn geçene kadar görünür. Robot görünüyorsa onun iç yanında
 * ([bubbleOnRight]: robot solda ise sağında), değilse ekranın üst ortasında. Ekran okuyucuya kibarca duyurulur.
 */
@Composable
fun BoxScope.TranslationStartedBubble(startedAtMs: Long?, robotVisible: Boolean, bubbleOnRight: Boolean, robotBottomOffset: Dp) {
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(startedAtMs) {
        val at = startedAtMs ?: run { visible = false; return@LaunchedEffect }
        val left = STARTED_NOTICE_MS - (System.currentTimeMillis() - at)
        if (left <= 0) { visible = false; return@LaunchedEffect }
        visible = true
        delay(left)
        visible = false
    }
    val inset = RobotLayout.BUBBLE_INSET.dp
    val side = RobotLayout.SIDE.dp
    val place = if (robotVisible) {
        Modifier.align(if (bubbleOnRight) AbsoluteAlignment.BottomLeft else AbsoluteAlignment.BottomRight).windowInsetsPadding(RobotInsets)
            .absolutePadding(left = if (bubbleOnRight) inset else side, right = if (bubbleOnRight) side else inset,
                bottom = robotBottomOffset)
            .heightIn(min = RobotLayout.SIZE.dp)
    } else {
        Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 12.dp, start = 20.dp, end = 20.dp)
    }
    Box(place, contentAlignment = if (bubbleOnRight) AbsoluteAlignment.CenterLeft else AbsoluteAlignment.CenterRight) {
        AnimatedVisibility(
            visible,
            // Robotun yanından çıkar (Mac: .move(edge: .leading)).
            enter = slideInHorizontally { w -> if (bubbleOnRight) -w / 3 else w / 3 } + fadeIn(),
            exit = fadeOut(tween(600)),
        ) {
            Text(
                stringResource(R.string.translation_started_notice),
                fontSize = 14.sp, lineHeight = 18.sp, fontWeight = FontWeight.Bold, color = Color.White,
                modifier = Modifier.widthIn(max = 250.dp)
                    .clip(RoundedCornerShape(50)).background(Color.Black.copy(alpha = 0.55f))
                    .border(1.dp, Color.White.copy(alpha = 0.14f), RoundedCornerShape(50))
                    .padding(horizontal = 14.dp, vertical = 8.dp)
                    .semantics { liveRegion = LiveRegionMode.Polite },
            )
        }
    }
}
