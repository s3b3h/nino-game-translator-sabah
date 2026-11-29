// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.link.IconPlaceholders
import com.ninotranslator.core.link.LinkIcon
import java.io.ByteArrayOutputStream
import java.util.Base64
import java.util.zip.CRC32
import java.util.zip.Deflater
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Karenin bir bölgesinin pikselleri (0xRRGGBB): tuş simgesi aranırken kullanılır. Renkli kopya ([RgbImage]) ya da
 * gri kırpma ([LumaPlane]; renkli yüz tuşu adlanamaz, görüntüsü gider). [region] bölgenin kareye göre yeri.
 */
class IconPixels(val region: LiveRegion, val width: Int, val height: Int, private val sample: (Int, Int) -> Int) {
    fun rgb(x: Int, y: Int) = sample(x.coerceIn(0, width - 1), y.coerceIn(0, height - 1))

    /** Kare kutusunun bu bölgedeki piksel dikdörtgeni (sol, üst, sağ, alt; kesirli). */
    fun pixels(b: LiveBox): DoubleArray {
        val r = region.fromFrame(b)
        return doubleArrayOf(r.left * width, r.top * height, r.right * width, r.bottom * height)
    }

    /** Piksel dikdörtgeni → kare kutusu. */
    fun frameBox(x0: Double, y0: Double, x1: Double, y1: Double) =
        region.toFrame(LiveBox(x0 / width, y0 / height, x1 / width, y1 / height))

    /**
     * Piksel dikdörtgeninin [w]×[h] örneği: her çıkış pikseli kapladığı kaynak piksellerin ortalaması (büyütmede en
     * yakın). Satır satır 0xRRGGBB.
     */
    fun resample(x0: Double, y0: Double, x1: Double, y1: Double, w: Int, h: Int): IntArray {
        val out = IntArray(w * h)
        val sx = (x1 - x0) / w; val sy = (y1 - y0) / h
        for (oy in 0 until h) {
            val ya = (y0 + oy * sy).toInt(); val yb = maxOf(ya + 1, (y0 + (oy + 1) * sy).toInt())
            for (ox in 0 until w) {
                val xa = (x0 + ox * sx).toInt(); val xb = maxOf(xa + 1, (x0 + (ox + 1) * sx).toInt())
                var r = 0; var g = 0; var b = 0; var n = 0
                for (y in ya until yb) for (x in xa until xb) { val p = rgb(x, y); r += (p shr 16) and 255; g += (p shr 8) and 255; b += p and 255; n++ }
                out[oy * w + ox] = ((r / n) shl 16) or ((g / n) shl 8) or (b / n)
            }
        }
        return out
    }

    companion object {
        fun of(img: RgbImage, region: LiveRegion = LiveRegion.FULL) = IconPixels(region, img.width, img.height) { x, y -> img.rgb(x, y) }
        fun of(plane: LumaPlane, region: LiveRegion) = IconPixels(region, plane.width, plane.height) { x, y ->
            val l = plane.at(x, y); (l shl 16) or (l shl 8) or l
        }
    }
}

/**
 * Satır içindeki kumanda tuşu simgesi (NinoCore `GameReading.ButtonIcons`, oyun-okuma §4.4): satırın kutusunda bağlı
 * bileşenlerle simge (harflerden uzun, kare leke) bulunur, metne `⟦T1⟧` yer tutucusu konur. Bilinen PS5 tuşları
 * adıyla (`dpad-right`, `cross`, `L2`; TV vektör çizer), tanınmayan simge ≤ 8 KB PNG olarak gider. Okuma hattının
 * metnine dokunulmaz: yer tutucu, öğe çevrilmeden hemen önce konur ([prepare]).
 */
object ButtonIcons {
    data class Found(val box: LiveBox, val name: String?, val png: ByteArray?, val wordIndex: Int)

    /** Çevirmene gidecek yer tutuculu metin ve simgeleri. */
    data class Prepared(val text: String, val icons: List<LinkIcon>) {
        val ids: List<String> get() = icons.map { it.id }
    }

    /** Yazı olarak okunan tuş adları ve simgeleri → protokol adı. */
    fun name(word: String): String? = when (val w = word.trim('(', ')', '[', ']', '{', '}')) {
        "L1", "L2", "L3", "R1", "R2", "R3" -> w
        "✕", "✖", "⨯" -> "cross"
        "○", "◯" -> "circle"
        "□", "▢", "◻" -> "square"
        "△", "▲" -> "triangle"
        "↑" -> "dpad-up"; "↓" -> "dpad-down"; "←" -> "dpad-left"; "→" -> "dpad-right"; "✜" -> "dpad"
        "OPTIONS" -> "options"; "TOUCHPAD" -> "touchpad"
        else -> null
    }

    private val JUNK = setOf('®', '©', '@', '&', '⊗', 'Ⓧ', 'ⓧ', '⨂', '◆', '*', '•', '●', '■', '(', ')', '[', ']',
        '{', '}', 'O', 'o', '0', 'C', 'c', 'Q', 'X', 'x', '+', '|', '/', '\\', '<', '>')

    /** Simge yerine okunan kırıntı (`®`, `)`, `OC`): en çok 3 karakter, hepsi simge okuyuşu işaretlerinden. */
    fun isJunk(word: String) = word.length in 1..3 && word.all { it in JUNK }

    /** Aynı sıradaki satır parçaları (simgede bölünmüş: `Hold OC` + `) to interact …`) tek satıra birleşir. */
    fun rows(lines: List<LiveLine>): List<LiveLine> {
        val out = ArrayList<LiveLine>()
        for (l in lines) {
            val b = l.box
            val i = if (b == null) -1 else out.indexOfLast { o ->
                val ob = o.box ?: return@indexOfLast false
                minOf(ob.bottom, b.bottom) - maxOf(ob.top, b.top) >= 0.5 * minOf(ob.height, b.height)
            }
            if (i >= 0) {
                val ob = out[i].box!!
                val text = if (ob.left <= b!!.left) out[i].text + " " + l.text else l.text + " " + out[i].text
                out[i] = LiveLine(text, ob.union(b))
            } else out += l
        }
        return out
    }

    private class Slot(val index: Int, val replace: Boolean, var name: String?, var png: ByteArray?)

    /**
     * Satırları (alt alta, kare kutulu) yer tutuculu metne çevirir; [image] verilirse simge görüntüde de aranır. Yer
     * tutucular soldan sağa, üstten alta `T1`, `T2` … (en çok 8). Simge yoksa metin satırların kendisidir.
     */
    fun prepare(lines: List<LiveLine>, image: IconPixels?): Prepared {
        val icons = ArrayList<LinkIcon>()
        val outLines = ArrayList<String>()
        for (line in rows(lines)) {
            val words = GameWords.words(line.text)
            val slots = ArrayList<Slot>()
            for ((i, w) in words.withIndex()) name(w)?.let { slots += Slot(i, true, it, null) }
            if (image != null && line.box != null) {
                for (f in find(image, line)) {
                    val real = words.indices.filter { !isJunk(words[it]) }
                    val at = if (f.wordIndex < real.size) real[f.wordIndex] else words.size
                    val near = slots.firstOrNull { kotlin.math.abs(it.index - at) <= 1 && it.replace }
                    if (near != null) { if (near.name == null) { near.name = f.name; near.png = f.png }; continue }
                    var lo = at; var hi = at
                    while (lo > 0 && isJunk(words[lo - 1])) lo--
                    while (hi < words.size && isJunk(words[hi])) hi++
                    if (lo < hi) {
                        slots += Slot(lo, true, f.name, f.png)
                        for (k in lo + 1 until hi) slots += Slot(k, true, null, null)
                        continue
                    }
                    slots += Slot(at, false, f.name, f.png)
                }
            }
            slots.sortWith(compareBy<Slot> { it.index }.thenBy { if (it.replace) 0 else 1 })
            val tags = HashMap<Int, ArrayList<String>>()
            val replaced = HashSet<Int>()
            for (s in slots) {
                if (s.replace && s.name == null && s.png == null) { replaced += s.index; continue }
                if (icons.size >= LinkIcon.MAX_COUNT || (s.name == null && s.png == null)) continue
                val id = "T${icons.size + 1}"
                icons += LinkIcon(id, s.name, s.png?.let { Base64.getEncoder().encodeToString(it) })
                tags.getOrPut(s.index) { ArrayList() } += IconPlaceholders.tag(id)
                if (s.replace) replaced += s.index
            }
            val out = ArrayList<String>()
            for (i in 0..words.size) {
                tags[i]?.let { out += it }
                if (i < words.size && i !in replaced) out += words[i]
            }
            outLines += out.joinToString(" ")
        }
        return Prepared(outLines.joinToString("\n"), icons)
    }

    // ---- görüntüde arama ----

    /** Satır yüksekliği bu kadar piksele getirilir (eşikler buna göre). */
    private const val UNIT = 32.0

    private data class Blob(var x0: Int, var x1: Int, var y0: Int, var y1: Int, var ink: Int) {
        val width get() = x1 - x0 + 1
        val height get() = y1 - y0 + 1
        val midX get() = (x0 + x1) / 2.0
        fun contains(o: Blob) = o.x0 >= x0 && o.x1 <= x1 && o.y0 >= y0 && o.y1 <= y1
    }

    private class Scan(val parts: List<Blob>, val area: DoubleArray, val w: Int, val h: Int)

    private fun gray(p: Int) = 0.299 * ((p shr 16) and 255) + 0.587 * ((p shr 8) and 255) + 0.114 * (p and 255)

    private fun quantile(sorted: DoubleArray, q: Double) = sorted[((sorted.size - 1) * q).roundToInt()]

    /**
     * Satırın kutusu (üstüne/altına 0,45, yanlarına 1,8 satır boyu payla) kesilir, satır boyu 32 piksele getirilir,
     * zeminden belirgin ayrılan pikseller (mürekkep) bağlı bileşenlere ayrılır.
     */
    private fun scan(image: IconPixels, box: LiveBox): Scan? {
        val p = image.pixels(box)
        val hpx = p[3] - p[1]
        if (hpx < 8 || p[2] <= p[0]) return null
        val area = doubleArrayOf(
            maxOf(0.0, p[0] - 1.8 * hpx), maxOf(0.0, p[1] - 0.45 * hpx),
            minOf(image.width.toDouble(), p[2] + 1.8 * hpx), minOf(image.height.toDouble(), p[3] + 0.45 * hpx),
        )
        if (area[2] - area[0] < 2 || area[3] - area[1] < 2) return null
        val scale = UNIT / hpx
        val w = maxOf(8, ((area[2] - area[0]) * scale).roundToInt()); val h = maxOf(8, ((area[3] - area[1]) * scale).roundToInt())
        if (w > 4_000) return null
        val px = image.resample(area[0], area[1], area[2], area[3], w, h)
        val g = DoubleArray(w * h) { gray(px[it]) }
        val sorted = g.sortedArray()
        val bg = if (sorted.size % 2 == 1) sorted[sorted.size / 2] else (sorted[sorted.size / 2 - 1] + sorted[sorted.size / 2]) / 2
        // Açık yazı mı koyu yazı mı: zeminden hangi yöne daha çok sapma var?
        val light = quantile(sorted, 0.98) - bg >= bg - quantile(sorted, 0.02)
        val mask = BooleanArray(w * h) { if (light) g[it] - bg > 60 else bg - g[it] > 60 }
        val label = IntArray(w * h) { -1 }
        val parts = ArrayList<Blob>()
        val stack = ArrayDeque<Int>()
        for (start in 0 until w * h) {
            if (!mask[start] || label[start] >= 0) continue
            val b = Blob(w, -1, h, -1, 0)
            label[start] = parts.size; stack.addLast(start)
            while (stack.isNotEmpty()) {
                val q = stack.removeLast()
                val x = q % w; val y = q / w
                b.x0 = minOf(b.x0, x); b.x1 = maxOf(b.x1, x); b.y0 = minOf(b.y0, y); b.y1 = maxOf(b.y1, y); b.ink++
                if (x + 1 < w) visit(q + 1, mask, label, parts.size, stack)
                if (x > 0) visit(q - 1, mask, label, parts.size, stack)
                if (y + 1 < h) visit(q + w, mask, label, parts.size, stack)
                if (y > 0) visit(q - w, mask, label, parts.size, stack)
            }
            parts += b
        }
        return Scan(parts.filter { it.ink >= 3 }.sortedBy { it.x0 }, area, w, h)
    }

    private fun visit(q: Int, mask: BooleanArray, label: IntArray, id: Int, stack: ArrayDeque<Int>) {
        if (mask[q] && label[q] < 0) { label[q] = id; stack.addLast(q) }
    }

    /**
     * Satırın içindeki simgeler. Simge: harflerden belirgin uzun (≥ 1,15 × satır boyu, ≥ 1,6 × harflerin ortanca
     * boyu), kabaca kare (en/boy 0,6–1,6), kesilen alanın kenarına değmeyen bağlı leke; içindeki parçalar ona katılır.
     * Önündeki sözcük sayısı soldaki sözcük kümelerinden bulunur.
     */
    fun find(image: IconPixels, line: LiveLine): List<Found> {
        val box = line.box ?: return emptyList()
        val s = scan(image, box) ?: return emptyList()
        val parts = s.parts.filter { it.y0 > 0 && it.y1 < s.h - 1 && it.x0 > 0 && it.x1 < s.w - 1 }
        if (parts.size < 2) return emptyList()
        val letter = GameWords.median(parts.map { it.height.toDouble() }) ?: UNIT
        var icons = parts.filter { b ->
            val hgt = b.height.toDouble(); val ratio = b.width / hgt
            hgt >= 1.15 * UNIT && hgt <= 2.2 * UNIT && hgt >= 1.6 * letter && ratio in 0.6..1.6
        }
        icons = icons.filter { i -> icons.none { it !== i && it != i && it.contains(i) } }
        if (icons.isEmpty()) return emptyList()
        // Yazı: simgelerin içinde olmayan parçalar; sözcüklere kümelenir (harf arası < 0,2 satır boyu).
        val text = parts.filter { p -> icons.none { it.contains(p) || it == p } }
        val words = ArrayList<Blob>()
        for (p in text) {
            val last = words.lastOrNull()
            if (last != null && p.x0 - last.x1 <= (UNIT * 0.2).toInt()) {
                last.x1 = maxOf(last.x1, p.x1); last.y0 = minOf(last.y0, p.y0); last.y1 = maxOf(last.y1, p.y1); last.ink += p.ink
            } else words += p.copy()
        }
        val wordCount = GameWords.words(line.text).count { !isJunk(it) }
        val aw = s.area[2] - s.area[0]; val ah = s.area[3] - s.area[1]
        return icons.map { b ->
            val fb = image.frameBox(s.area[0] + b.x0.toDouble() / s.w * aw, s.area[1] + b.y0.toDouble() / s.h * ah,
                s.area[0] + (b.x1 + 1).toDouble() / s.w * aw, s.area[1] + (b.y1 + 1).toDouble() / s.h * ah)
            var index = words.count { it.midX < b.midX }
            if (words.size != wordCount) {
                // Kümeler sözcüklerle tutmuyor: satırdaki konumundan oranla.
                val t = (fb.midX - box.left) / maxOf(box.width, 1e-6)
                index = (wordCount * t).roundToInt()
            }
            val name = classify(image, fb)
            Found(fb, name, if (name == null) png(image, fb) else null, index.coerceIn(0, wordCount))
        }
    }

    // ---- tanıma (renk ve şekil; model yok) ----

    /**
     * Bilinen PS5 tuşu mu? D-pad (halka + dört kol; parlak kol yönü verir) ve PS rozeti biçimindeki renkli yüz tuşları.
     * Emin değilse null (görüntü gider).
     */
    fun classify(image: IconPixels, box: LiveBox): String? {
        val n = 21
        val p = image.pixels(box)
        if (p[2] - p[0] < 1 || p[3] - p[1] < 1) return null
        val px = image.resample(maxOf(0.0, p[0]), maxOf(0.0, p[1]), minOf(image.width.toDouble(), p[2]), minOf(image.height.toDouble(), p[3]), n, n)
        fun lum(x: Int, y: Int) = gray(px[y * n + x])
        fun mean(cx: Int, cy: Int, r: Int = 1): Double {
            var s = 0.0; var k = 0
            for (y in maxOf(0, cy - r)..minOf(n - 1, cy + r)) for (x in maxOf(0, cx - r)..minOf(n - 1, cx + r)) { s += lum(x, y); k++ }
            return s / maxOf(k, 1)
        }
        faceColor(px, n)?.let { return it }
        val c = n / 2; val d = (n * 0.3).roundToInt()
        val arms = listOf("up" to mean(c, c - d), "down" to mean(c, c + d), "left" to mean(c - d, c), "right" to mean(c + d, c))
        val dd = (d * 0.75).roundToInt()
        val diagonals = listOf(mean(c - dd, c - dd), mean(c + dd, c - dd), mean(c - dd, c + dd), mean(c + dd, c + dd))
        val ring = (0 until 16).map { k ->
            val a = k / 16.0 * 2 * Math.PI; val r = n * 0.44
            lum((c + r * cos(a)).roundToInt().coerceIn(0, n - 1), (c + r * sin(a)).roundToInt().coerceIn(0, n - 1))
        }
        val armValues = arms.map { it.second }.sorted()
        val darkest = diagonals.max()
        val ringLow = ring.sorted()[3]
        if (armValues[0] - darkest < 30 || ringLow - darkest < 30) return null
        val brightest = arms.maxBy { it.second }
        if (brightest.second - armValues[2] >= 35) return "dpad-" + brightest.first
        return "dpad"
    }

    /**
     * Yüz tuşu: PS rozeti biçimi şart: dış halka renksiz ve doygun pikseller ortadaki diskte (yarıçap < 0,42); onların
     * ¾'ü tek renkse yeşil üçgen, kırmızı daire, mavi çarpı, pembe kare. Tutmazsa null.
     */
    private fun faceColor(px: IntArray, n: Int): String? {
        val counts = HashMap<String, Int>()
        var saturated = 0; var outside = 0
        val c = (n - 1) / 2.0
        fun rgb(i: Int) = doubleArrayOf(((px[i] shr 16) and 255) / 255.0, ((px[i] shr 8) and 255) / 255.0, (px[i] and 255) / 255.0)
        fun isSat(v: DoubleArray): Boolean { val mx = maxOf(v[0], v[1], v[2]); val mn = minOf(v[0], v[1], v[2]); return mx > 0.35 && mx - mn > 0.3 * mx }
        for (y in 0 until n) for (x in 0 until n) {
            val v = rgb(y * n + x)
            if (!isSat(v)) continue
            val r = sqrt((x - c) * (x - c) + (y - c) * (y - c)) / n
            if (r >= 0.42) { outside++; continue }
            saturated++
            val mx = maxOf(v[0], v[1], v[2]); val mn = minOf(v[0], v[1], v[2])
            var hue = when (mx) { v[0] -> (v[1] - v[2]) / (mx - mn); v[1] -> 2 + (v[2] - v[0]) / (mx - mn); else -> 4 + (v[0] - v[1]) / (mx - mn) }
            hue = (hue * 60) % 360; if (hue < 0) hue += 360
            val name = when {
                hue >= 90 && hue < 170 -> "triangle"
                hue >= 190 && hue < 250 -> "cross"
                hue >= 290 && hue < 345 -> "square"
                hue >= 345 || hue < 20 -> "circle"
                else -> continue
            }
            counts[name] = (counts[name] ?: 0) + 1
        }
        if (saturated < n * n / 16 || outside * 8 > saturated) return null
        val bg = listOf(0, n - 1, n * (n - 1), n * n - 1).map { val v = rgb(it); (v[0] + v[1] + v[2]) / 3 }.average()
        var ring = 0
        for (k in 0 until 16) {
            val a = k / 16.0 * 2 * Math.PI; val r = n * 0.44
            val x = (c + r * cos(a)).roundToInt().coerceIn(0, n - 1); val y = (c + r * sin(a)).roundToInt().coerceIn(0, n - 1)
            val v = rgb(y * n + x)
            if (!isSat(v) && kotlin.math.abs((v[0] + v[1] + v[2]) / 3 - bg) > 0.2) ring++
        }
        val top = counts.maxByOrNull { it.value } ?: return null
        return if (ring >= 12 && top.value >= saturated * 3 / 4) top.key else null
    }

    // ---- kesilmiş görüntü ----

    /** En çok bu kadar bayt (TV'ye her mesajda gider; base64'le ~10,7 KB, 16 KB sınırının altında). */
    const val MAX_PNG_BYTES = 8_000

    /** Simgenin kendi arka planıyla küçük PNG'si: en uzun kenar en çok 48 piksel; 8 KB'ı aşarsa küçültülür. */
    fun png(image: IconPixels, box: LiveBox): ByteArray? {
        val p = image.pixels(box)
        val pad = (p[3] - p[1]) * 0.08
        val x0 = maxOf(0.0, p[0] - pad); val y0 = maxOf(0.0, p[1] - pad)
        val x1 = minOf(image.width.toDouble(), p[2] + pad); val y1 = minOf(image.height.toDouble(), p[3] + pad)
        if (x1 - x0 < 1 || y1 - y0 < 1) return null
        for (side in intArrayOf(48, 36, 28, 20)) {
            val s = minOf(1.0, side / maxOf(x1 - x0, y1 - y0))
            val w = maxOf(1, ((x1 - x0) * s).roundToInt()); val h = maxOf(1, ((y1 - y0) * s).roundToInt())
            val data = Png.encode(image.resample(x0, y0, x1, y1, w, h), w, h)
            if (data.size <= MAX_PNG_BYTES) return data
        }
        return null
    }
}

/** En küçük PNG yazıcı (8 bit RGB, süzgeçsiz satırlar, zlib). Android'de ImageIO yok. */
object Png {
    fun encode(rgb: IntArray, w: Int, h: Int): ByteArray {
        val raw = ByteArray(h * (1 + w * 3))
        var i = 0
        for (y in 0 until h) {
            raw[i++] = 0
            for (x in 0 until w) { val p = rgb[y * w + x]; raw[i++] = (p shr 16).toByte(); raw[i++] = (p shr 8).toByte(); raw[i++] = p.toByte() }
        }
        val def = Deflater(9)
        def.setInput(raw); def.finish()
        val z = ByteArrayOutputStream()
        val buf = ByteArray(4096)
        while (!def.finished()) { val n = def.deflate(buf); z.write(buf, 0, n) }
        def.end()
        val out = ByteArrayOutputStream()
        out.write(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A))
        val ihdr = ByteArrayOutputStream().apply { int(w); int(h); write(byteArrayOf(8, 2, 0, 0, 0)) }.toByteArray()
        chunk(out, "IHDR", ihdr); chunk(out, "IDAT", z.toByteArray()); chunk(out, "IEND", ByteArray(0))
        return out.toByteArray()
    }

    private fun ByteArrayOutputStream.int(v: Int) { write(v ushr 24); write(v ushr 16); write(v ushr 8); write(v) }

    private fun chunk(out: ByteArrayOutputStream, type: String, data: ByteArray) {
        out.int(data.size)
        val t = type.toByteArray(Charsets.US_ASCII)
        out.write(t); out.write(data)
        val crc = CRC32(); crc.update(t); crc.update(data)
        out.int(crc.value.toInt())
    }
}
