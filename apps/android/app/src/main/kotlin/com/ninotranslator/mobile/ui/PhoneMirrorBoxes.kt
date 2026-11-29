// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.LocalConfiguration
import com.ninotranslator.mobile.service.MirrorFocus
import com.ninotranslator.mobile.service.ScreenMirror
import com.ninotranslator.mobile.service.ScrollReturn
import kotlinx.coroutines.delay
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.unit.em
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.service.KeyGlyphs
import com.ninotranslator.mobile.service.MirrorBox
import com.ninotranslator.mobile.service.MirrorStrip
import com.ninotranslator.mobile.ui.theme.NinoColors

/** Telefon tam ekranındaki sade kutuların renkleri (siyah-beyaz; iOS ile aynı). */
internal object MirrorColors {
    val Panel = Color(0xFF0B0B0B)
    val Border = Color(0xFF333333)
    val Divider = Color(0xFF222222)
    val Incoming = Color(0xFF1F1F1F)
    val Outgoing = Color.White
    val Muted = Color(0xFF777777)
    val Body = Color(0xFFDDDDDD)
    val Target = Color(0xFFAAAAAA)
    val Strip = Color.White.copy(alpha = 0.75f)
    val Previous = Color(0xFF7C7A76)
    val Speaker = NinoColors.SubtitleYellow
    val Highlight = Color(0xFFFF7AB6)
}

/** Tuş işaretleri satır içinde kalın (L1–R3 "[L2]" biçiminde); `⟦sözcük⟧` pembe vurgu. */
internal fun withKeys(text: String): AnnotatedString = buildAnnotatedString {
    for (p in KeyGlyphs.split(text)) when (p.kind) {
        KeyGlyphs.Kind.TEXT -> append(p.text)
        KeyGlyphs.Kind.HIGHLIGHT -> withStyle(SpanStyle(color = MirrorColors.Highlight)) { append(p.text) }
        // Yön tuşu (d-pad): yazı işareti değil, çizilmiş d-pad simgesi ([keyInline]); Xbox düğmesine benzemesin.
        KeyGlyphs.Kind.KEY -> if (p.text == KeyGlyphs.DPAD) appendInlineContent(DPAD_INLINE, "[${p.text}]")
        else withStyle(SpanStyle(fontWeight = FontWeight.Bold)) {
            append(if (p.text.length == 2 && p.text[0] in "LR") "[${p.text}]" else p.text)
        }
    }
}

private const val DPAD_INLINE = "nino-dpad"

/** [withKeys] metninin satır içi simgeleri (d-pad); `Text(..., inlineContent = keyInline(renk))`. */
internal fun keyInline(color: Color): Map<String, InlineTextContent> = mapOf(
    DPAD_INLINE to InlineTextContent(Placeholder(1.1.em, 1.em, PlaceholderVerticalAlign.TextCenter)) { DpadIcon(color, Modifier.fillMaxSize()) },
)

/**
 * D-pad simgesi (TV sayfasındaki ve iOS'taki "dpad" ile aynı biçim): yuvarlak uçlu artı, her kolda içe bakan küçük
 * üçgen ok. Daire içinde işaret (Xbox düğmesi) değildir.
 */
@Composable
internal fun DpadIcon(color: Color, modifier: Modifier = Modifier) {
    Canvas(modifier) {
        val s = minOf(size.width, size.height)
        val o = Offset((size.width - s) / 2, (size.height - s) / 2)
        val arm = s * 0.36f
        val r = CornerRadius(s * 0.08f)
        val a = (s - arm) / 2
        drawRoundRect(color, topLeft = o + Offset(a, 0f), size = Size(arm, s), cornerRadius = r)
        drawRoundRect(color, topLeft = o + Offset(0f, a), size = Size(s, arm), cornerRadius = r)
        // Oklar: kolların içinde, zemin rengiyle oyulmuş.
        val cut = Color.Black.copy(alpha = 0.55f)
        val c = s / 2; val t = s * 0.09f; val near = s * 0.12f; val far = s * 0.3f
        fun tri(p1: Offset, p2: Offset, p3: Offset) = drawPath(Path().apply {
            moveTo(o.x + p1.x, o.y + p1.y); lineTo(o.x + p2.x, o.y + p2.y); lineTo(o.x + p3.x, o.y + p3.y); close()
        }, cut)
        tri(Offset(c, near), Offset(c - t, far - near * 0.2f), Offset(c + t, far - near * 0.2f))
        tri(Offset(c, s - near), Offset(c - t, s - far + near * 0.2f), Offset(c + t, s - far + near * 0.2f))
        tri(Offset(near, c), Offset(far - near * 0.2f, c - t), Offset(far - near * 0.2f, c + t))
        tri(Offset(s - near, c), Offset(s - far + near * 0.2f, c - t), Offset(s - far + near * 0.2f, c + t))
    }
}

/**
 * Üst alan (telefon yatay düzeni, iOS ile ortak): tek düzgün dikdörtgen kutu (yuvarlak köşe, koyu zemin, ince
 * kenar, ortalı). İçerik sığarsa tamamı; sığmazsa kutu en çok ekranın %55'i kadar ve parmakla kaydırılır, kaydırılabilen
 * kenar solar. Sohbette en yeni mesaj altta, kutu kendiliğinden en alta iner; kullanıcı yukarı kaydırırsa 5 sn sonra
 * en yeniye döner. İki öğe varsa en yenisi kutuda, öteki üstte küçük sekme; dokununca yer değiştirir ([MirrorFocus]).
 */
@Composable
internal fun MirrorBoxesArea(boxes: List<MirrorBox>, scale: Float, rtl: Boolean, modifier: Modifier = Modifier) {
    var choice by remember { mutableStateOf<MirrorFocus.Choice?>(null) }
    val pick = MirrorFocus.pick(boxes, choice)
    val screenH = LocalConfiguration.current.screenHeightDp.dp
    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        BoxWithConstraints(modifier, contentAlignment = Alignment.TopCenter) {
            val w = minOf(maxWidth * 0.94f, 560.dp)
            val areaH = maxHeight
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                pick.tab?.let { tab ->
                    Text(
                        tabLabel(tab), fontSize = (12 * scale).sp, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.widthIn(max = w * 0.7f).clip(RoundedCornerShape(50)).background(MirrorColors.Incoming)
                            .border(1.dp, MirrorColors.Border, RoundedCornerShape(50))
                            .clickable { choice = MirrorFocus.swap(boxes, choice) }.padding(horizontal = 12.dp, vertical = 4.dp),
                    )
                }
                val main = pick.main ?: return@Column
                val tabH = if (pick.tab != null) 30.dp else 0.dp
                AnimatedContent(
                    targetState = main,
                    contentKey = { it.key },
                    transitionSpec = { fadeIn(tween(300)) togetherWith fadeOut(tween(300)) },
                    contentAlignment = Alignment.TopCenter,
                    label = "kutu",
                ) { box ->
                    MirrorBoxView(box, scale, rtl, Modifier.width(w), minOf(areaH - tabH, screenH * 0.55f))
                }
            }
        }
    }
}

/** Sekmenin kısa yazısı: kutunun türü ve ilk sözcükleri. */
private fun tabLabel(b: MirrorBox): String = when (b) {
    is MirrorBox.Chat -> b.title.ifEmpty { "…" }
    is MirrorBox.Card -> b.title ?: b.body.firstOrNull().orEmpty()
    is MirrorBox.Notice -> b.text
    is MirrorBox.Lines -> b.lines.firstOrNull().orEmpty()
}.replace(Regex("⟦|⟧"), "").take(40)

@Composable
private fun MirrorBoxView(box: MirrorBox, scale: Float, rtl: Boolean, modifier: Modifier, maxHeight: Dp) {
    val dir = if (rtl) TextDirection.Rtl else TextDirection.Content
    val fs = (15 * scale).sp
    val lh = (19.5f * scale).sp
    val scroll = rememberScrollState()
    val chat = box is MirrorBox.Chat
    val follow = remember(box.key) { ScrollReturn() }
    // Kullanıcı kaydırınca dönüş sayacı kurulur; sohbet yenilenince ya da 5 sn dolunca en alta inilir.
    LaunchedEffect(scroll.isScrollInProgress) { if (scroll.isScrollInProgress && !autoScrolling) follow.userScrolled(ScreenMirror.nowMs()) }
    LaunchedEffect(box, scroll.maxValue, scroll.isScrollInProgress) {
        if (!chat || scroll.isScrollInProgress) return@LaunchedEffect
        val wait = follow.remainingMs(ScreenMirror.nowMs())
        if (wait > 0) delay(wait)
        autoScrolling = true
        try { scroll.animateScrollTo(scroll.maxValue) } finally { autoScrolling = false }
        follow.returned()
    }
    val shape = RoundedCornerShape(18.dp)
    Box(modifier.heightIn(max = maxHeight).clip(shape).background(MirrorColors.Panel).border(1.dp, MirrorColors.Border, shape)) {
        Column(Modifier.fillMaxWidth().verticalScroll(scroll).padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 12.dp)) {
            when (box) {
                is MirrorBox.Chat -> {
                    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                        if (box.title.isNotEmpty()) {
                            Text(box.title, fontSize = fs, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1,
                                overflow = TextOverflow.Ellipsis, style = TextStyle(textDirection = dir))
                        }
                        Text(stringResource(R.string.phone_box_label), fontSize = (11 * scale).sp, color = MirrorColors.Muted, maxLines = 1)
                    }
                    Box(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 4.dp).height(1.dp).background(MirrorColors.Divider))
                    // Bütün balonlar, eskiden yeniye; en yenisi altta.
                    box.bubbles.forEach { b -> Bubble(b.text, b.outgoing, fs, lh, dir) }
                }
                is MirrorBox.Card -> {
                    box.title?.let {
                        Text(withKeys(it), fontSize = fs, lineHeight = lh, fontWeight = FontWeight.SemiBold, color = Color.White, inlineContent = keyInline(Color.White),
                            style = TextStyle(textDirection = dir), modifier = Modifier.padding(bottom = 4.dp))
                    }
                    // Birden çok satırda son satır (hedef) biraz soluk.
                    box.body.forEachIndexed { i, p ->
                        val target = box.body.size > 1 && i == box.body.lastIndex
                        Text(withKeys(p), fontSize = fs, lineHeight = lh, color = if (target) MirrorColors.Target else MirrorColors.Body,
                            inlineContent = keyInline(if (target) MirrorColors.Target else MirrorColors.Body),
                            style = TextStyle(textDirection = dir), modifier = Modifier.padding(vertical = 2.dp))
                    }
                }
                // Mesaj / arama kartı: tek satır, başta simge.
                is MirrorBox.Notice -> Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Icon(if (box.call) Icons.Filled.Call else Icons.Filled.ChatBubble, contentDescription = null, tint = MirrorColors.Muted,
                        modifier = Modifier.size((16 * scale).dp))
                    Spacer(Modifier.width(10.dp))
                    Text(withKeys(box.text), fontSize = fs, lineHeight = lh, color = Color.White, inlineContent = keyInline(Color.White),
                        style = TextStyle(textDirection = dir), modifier = Modifier.padding(vertical = 2.dp))
                }
                is MirrorBox.Lines -> box.lines.forEach { l ->
                    Text(withKeys(l), fontSize = fs, lineHeight = lh, color = Color.White, inlineContent = keyInline(Color.White),
                        style = TextStyle(textDirection = dir), modifier = Modifier.padding(vertical = 3.dp))
                }
            }
        }
        // Kaydırılabildiğini belli eden solma kenarları.
        if (scroll.canScrollBackward) {
            Box(Modifier.align(Alignment.TopCenter).fillMaxWidth().height(22.dp)
                .background(Brush.verticalGradient(listOf(MirrorColors.Panel, Color.Transparent))))
        }
        if (scroll.canScrollForward) {
            Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(22.dp)
                .background(Brush.verticalGradient(listOf(Color.Transparent, MirrorColors.Panel))))
        }
    }
}

/** Kendiliğinden kaydırma sürerken kullanıcı kaydırması sayılmaz. */
private var autoScrolling = false

@Composable
private fun Bubble(text: String, outgoing: Boolean, fs: TextUnit, lh: TextUnit, dir: TextDirection) {
    val shape = if (outgoing) RoundedCornerShape(14.dp, 14.dp, 4.dp, 14.dp) else RoundedCornerShape(14.dp, 14.dp, 14.dp, 4.dp)
    BoxWithConstraints(Modifier.fillMaxWidth().padding(vertical = 3.dp), contentAlignment = if (outgoing) Alignment.CenterEnd else Alignment.CenterStart) {
        Text(
            withKeys(text), fontSize = fs, lineHeight = lh,
            color = if (outgoing) Color.Black else Color.White, style = TextStyle(textDirection = dir),
            inlineContent = keyInline(if (outgoing) Color.Black else Color.White),
            modifier = Modifier.widthIn(max = maxWidth * 0.78f).clip(shape)
                .background(if (outgoing) MirrorColors.Outgoing else MirrorColors.Incoming).padding(horizontal = 11.dp, vertical = 6.dp),
        )
    }
}

/** Altyazının hemen üstündeki ince satırlar (görev şeridi, köşe yazıları; en çok 2). */
@Composable
internal fun MirrorStrips(strips: List<MirrorStrip>, scale: Float, rtl: Boolean) {
    if (strips.isEmpty()) return
    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            strips.take(2).forEach { s ->
                Text(withKeys(s.text.replace('\n', ' ')), fontSize = (13 * scale).sp, color = MirrorColors.Strip, maxLines = 2,
                    inlineContent = keyInline(MirrorColors.Strip),
                    overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center,
                    style = TextStyle(textDirection = if (rtl) TextDirection.Rtl else TextDirection.Content))
            }
            Spacer(Modifier.height(4.dp))
        }
    }
}
