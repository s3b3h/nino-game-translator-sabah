// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.link.IconPlaceholders
import com.ninotranslator.core.link.LinkIcon
import kotlin.math.roundToInt

/**
 * Kırpmanın yarım çözünürlüklü U ve V düzlemleri (kırpma çift sol/üstten başlar: piksel (x, y) → `(y/2)·width + x/2`).
 * Tuş simgesinin rengi için (renkli yüz tuşu adıyla gider).
 */
class ChromaCrop(val u: ByteArray, val v: ByteArray, val width: Int, val height: Int)

/** Okunan bölgenin pikselleri (gri kırpma, varsa renk düzlemleriyle) → [IconPixels]. */
fun IconPixels.Companion.of(plane: LumaPlane, region: LiveRegion, chroma: ChromaCrop?): IconPixels {
    if (chroma == null) return of(plane, region)
    return IconPixels(region, plane.width, plane.height) { x, y ->
        val yy = plane.at(x, y)
        val ci = ((y / 2).coerceAtMost(chroma.height - 1)) * chroma.width + (x / 2).coerceAtMost(chroma.width - 1)
        val uu = (chroma.u[ci].toInt() and 0xFF) - 128
        val vv = (chroma.v[ci].toInt() and 0xFF) - 128
        val c = 1.164 * (yy - 16)
        val r = (c + 1.596 * vv).roundToInt().coerceIn(0, 255)
        val g = (c - 0.392 * uu - 0.813 * vv).roundToInt().coerceIn(0, 255)
        val b = (c + 2.017 * uu).roundToInt().coerceIn(0, 255)
        (r shl 16) or (g shl 8) or b
    }
}

/**
 * Altyazı yolunda tuş simgesi (Mac `SubtitleSession.translate`, oyun-okuma §4.4): satır içindeki tuş görüntüden (ya da
 * yazı olarak okunan `L2`, `✕`) bulunur, satır `⟦T1⟧` yer tutucusuyla tek parça çevrilir. Okuma hattının metnine
 * (sabitleyici, sıra) dokunulmaz; simge yalnız çevirmene gitmeden hemen önce aranır. Konuşan etiketli satırda
 * (diyalog) aranmaz.
 */
object SubtitleIcons {
    /** Altyazının görüntüsü: okumanın satırları (kutular kareye göre) ve bölgenin pikselleri. */
    class Shot(val text: String, val lines: List<LiveLine>, val image: IconPixels?)

    /**
     * Çevrilecek [text]in satırları kutularıyla: okumanın metni aynıysa onun satırları; değilse (sırada birleşmiş
     * okuma) metnin satırları, okumanın birleşik kutusu satır sayısına eşit bölünerek.
     */
    fun lines(text: String, shot: Shot?): List<LiveLine> {
        val texts = text.split('\n').map { it.trim() }.filter { it.isNotEmpty() }
        if (shot == null) return texts.map { LiveLine(it) }
        if (shot.lines.map { it.text.trim() } == texts) return shot.lines
        val boxes = shot.lines.mapNotNull { it.box }
        if (boxes.size != shot.lines.size || boxes.isEmpty() || texts.isEmpty()) return texts.map { LiveLine(it) }
        val b = boxes.reduce(LiveBox::union)
        val step = b.height / texts.size
        return texts.mapIndexed { i, t -> LiveLine(t, LiveBox(b.left, b.top + i * step, b.right, b.top + (i + 1) * step)) }
    }

    /** Simgeli satırın yer tutuculu metni ve simgeleri; simge yoksa ya da satır konuşan etiketliyse null. */
    fun prepare(text: String, shot: Shot?): ButtonIcons.Prepared? {
        if (text.split('\n').any { SpeakerPrefix.parse(it.trim()) != null }) return null
        val p = ButtonIcons.prepare(lines(text, shot), shot?.image)
        return p.takeIf { it.icons.isNotEmpty() }
    }

    /** Çeviride kaybolan yer tutucular yerine konur. */
    fun finish(translation: String, p: ButtonIcons.Prepared, language: String): String =
        IconPlaceholders.ensure(translation.trim(), p.ids, language)

    /** Satırların başındaki ve sonundaki simge kırıntıları (`OC`, `®`, `)`; [ButtonIcons.isJunk]) atılır. */
    fun withoutEdgeCrumbs(text: String): String = text.split('\n').joinToString("\n") { line ->
        val w = GameWords.words(line).toMutableList()
        while (w.size > 1 && ButtonIcons.isJunk(w.first())) w.removeAt(0)
        while (w.size > 1 && ButtonIcons.isJunk(w.last())) w.removeAt(w.lastIndex)
        if (w.size == GameWords.words(line).size) line else w.joinToString(" ")
    }

    /**
     * Tuşlu ve tuşsuz okuma aynı altyazı mı? Simge bazen kırıntı olarak satırın başında ya da sonunda okunur
     * (`OC Hold to …`): sabitleyici bunu "başa sözcük eklendi" sayıp yeni satır sanmasın. Ortadaki kırıntı
     * benzerlikle zaten aynı sayılır.
     */
    fun sameIgnoringCrumbs(reading: String, shown: String): Boolean {
        val a = withoutEdgeCrumbs(reading)
        return a != reading && LiveText.key(a) == LiveText.key(withoutEdgeCrumbs(shown))
    }

    /** Gösterilen metinde kalan yer tutucuların simgeleri. */
    fun used(text: String, icons: List<LinkIcon>): List<LinkIcon> {
        if (icons.isEmpty()) return icons
        val ids = IconPlaceholders.ids(text).toSet()
        return icons.filter { it.id in ids }
    }
}
