// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import java.util.Locale

/**
 * Görev şeridi (NinoCore `Corners.questStripLines`, okuma-hatti §12.4): görev çizgisinin altında, ortadaki satır.
 * Çevirisi orijinal satırın kutusunu tam örten düz öğedir (`plain` değil). Kutular kareye göre.
 */
object QuestStrip {
    /** Şeridin arandığı kutu. */
    fun box(questLine: Double) = LiveBox(0.08, questLine, 0.92, 0.995)

    /** Şerit satırları: görev çizgisinin altında, ortada; konuşan önekli ve altyazının tekrarı olanlar atılır. */
    fun lines(all: List<LiveLine>, questLine: Double, subtitle: String? = null, subtitleBox: LiveBox? = null): List<LiveLine> {
        val strip = box(questLine)
        return all.filter { l ->
            val b = l.box ?: return@filter false
            if (b.midY < strip.top || b.midY > strip.bottom || b.midX < strip.left || b.midX > strip.right) return@filter false
            if (SpeakerPrefix.parse(l.text) != null || b.midX < 0.32 || b.midX > 0.68) return@filter false
            if (subtitleBox != null && GameWords.intersects(b, subtitleBox, 0.01)) return@filter false
            if (subtitle != null) {
                val k = LiveText.key(l.text); val sk = LiveText.key(subtitle)
                if (k.length >= 6 && (sk.contains(k) || k.contains(sk))) return@filter false
                val w = GameWords.keyWords(l.text)
                val sw = GameWords.keyWords(subtitle).toSet()
                if (w.isNotEmpty() && w.count { it in sw } >= 0.5 * w.size) return@filter false
            }
            GameWords.letters(l.text) >= 2
        }.sortedBy { it.box!!.top }
    }

    /** Öğe: orijinal satırların kutusu, satır boyu ortanca yükseklik. */
    fun element(lines: List<LiveLine>, translation: String, icons: List<com.ninotranslator.core.link.LinkIcon> = emptyList()): GameElement? {
        val boxes = lines.mapNotNull { it.box }
        if (boxes.isEmpty() || translation.isBlank()) return null
        // Yalnız metinde yer tutucusu kalan simgeler gider.
        val used = com.ninotranslator.core.link.IconPlaceholders.ids(translation).toSet()
        return GameElement(GameElement.QUEST_STRIP, "quest", boxes.reduce(LiveBox::union), translation, GameWords.median(boxes.map { it.height }) ?: 0.03,
            icons = icons.filter { it.id in used })
    }
}

/**
 * Köşe yazısının kararlılığı ve hafızası (NinoCore `CornerTracker`; kalkma kuralı ortak histerezisle). [stable]
 * açıkken yazı ancak iki okuma aynıysa çevrilir (görev şeridi); kapalıyken ilk görülüşte (seyrek okunan sağ üst
 * bildirim). Hafızadaki çeviri her kararlı okumada yeniden verilir. Hedef dilde görülen yazıdan sonra 15 sn susar.
 */
class StripWatcher(
    private val stable: Boolean = true,
    private val isTarget: (String) -> Boolean = { false },
    private val memorySize: Int = 40,
) {
    sealed interface Step {
        data object Wait : Step
        data object Missing : Step
        data class Translate(val text: String) : Step
        data class Show(val source: String, val translation: String) : Step
    }

    private var previous: String? = null
    private var translating: String? = null
    private var silentUntil = Long.MIN_VALUE
    private val memory = ArrayList<Pair<String, String>>()

    @Synchronized fun observe(text: String?, nowMs: Long): Step {
        val t = text?.let(GameWords::squeeze).orEmpty()
        if (t.isEmpty()) { previous = null; return Step.Missing }
        val ok = !stable || previous?.let { close(it, t) } == true
        previous = t
        if (!ok) return Step.Wait
        if ((text ?: t).split('\n').any { isTarget(it.trim()) } || isTarget(t)) { silentUntil = nowMs + SILENCE_MS; return Step.Wait }
        if (nowMs < silentUntil) { previous = null; return Step.Wait }
        memory.lastOrNull { close(it.first, t) }?.let { return Step.Show(t, it.second) }
        if (translating == t) return Step.Wait
        translating = t
        return Step.Translate(t)
    }

    @Synchronized fun translated(source: String, translation: String) {
        if (translating == source) translating = null
        memory.add(source to translation)
        while (memory.size > memorySize) memory.removeAt(0)
    }

    @Synchronized fun failed(source: String) { if (translating == source) translating = null }

    @Synchronized fun reset() { previous = null; translating = null }

    companion object {
        const val SILENCE_MS = 15_000L
        fun close(a: String, b: String) = LiveText.key(a) == LiveText.key(b) || (a.length >= 30 && GameWords.ratio(a, b) >= 0.8)
    }
}

/**
 * Sağ üstteki kısa oyun bildirimi (`Map updated`; NinoCore `Corners.topRightNotice`): x ≥ 0,70, y 0,12–0,45 içinde
 * küçük harfli, 2–8 sözcüklü tek satır. Baştaki/sondaki simge kırıntıları atılır; para ve rakamlı satırlar ile harita
 * tuşları sayılmaz. Menü/harita açıkken aranmaz.
 */
object TopRightNotice {
    private val MAP_BUTTONS = setOf(
        "recenter", "2d view", "3d view", "add marker", "remove marker", "set destination",
        "remove destination", "close menu", "view on map", "markers", "cinematic",
    )

    fun find(lines: List<LiveLine>): LiveLine? = lines.mapNotNull { l ->
        val b = l.box ?: return@mapNotNull null
        if (b.left < 0.70 || b.top < 0.12 || b.bottom > 0.45) return@mapNotNull null
        val words = GameWords.words(l.text).toMutableList()
        var lead = 0
        while (words.size > 1 && (words[0].length <= 1 || words[0].none { it.isLetter() })) { lead += words[0].length + 1; words.removeAt(0) }
        while (words.size > 1 && (words.last().length <= 1 || words.last().none { it.isLetter() })) words.removeAt(words.lastIndex)
        val text = words.joinToString(" ")
        if (words.count { w -> w.count { it.isLetter() } >= 2 } !in 2..8 || !GameWords.hasLower(text)) return@mapNotNull null
        if (text.any { it.isDigit() || it == '$' } || isMapButton(text)) return@mapNotNull null
        val left = b.left + b.width * lead / maxOf(1, l.text.length)
        LiveLine(text, b.copy(left = left))
    }.minByOrNull { it.box!!.top }

    /** Öğe: koyu buzlu kutu, yazının üstünde; sağ kenarı sabit, sola doğru uzar. */
    fun element(b: LiveBox, translation: String): GameElement {
        val lh = minOf(maxOf(b.height, 0.026), 0.04) * 0.9
        val clean = GameWords.withoutIcons(translation)
        val right = minOf(0.995, b.right + 0.006)
        val width = minOf(0.45, maxOf(b.width + 0.012, clean.length * lh * 0.5 * 9 / 16 + 0.02))
        return GameElement.darkFrost(GameElement.CORNER, "top-right", LiveBox(maxOf(0.0, right - width), b.top - 0.006, right, b.bottom + 0.006), clean, lh)
    }

    /** Menü satırı temizliği (NinoCore `Corners.cleanMenuLine`). */
    fun cleanMenuLine(text: String): String {
        val parts = GameWords.words(text).toMutableList()
        while (parts.size > 1) {
            val f = parts[0]
            if (f.none { it.isLetter() } || (f.length <= 2 && f.none { it.isLetterOrDigit() })) parts.removeAt(0) else break
        }
        if (parts.size > 1 && parts[1].first().isUpperCase()) {
            val f = parts[0]
            if ((f.length <= 2 && f.all { it.isLetter() && it.isLowerCase() }) || f == "Il" || f == "II") parts.removeAt(0)
        }
        while (parts.size > 1 && parts.last().none { it.isLetterOrDigit() }) parts.removeAt(parts.lastIndex)
        return parts.joinToString(" ")
    }

    /** Harita tuşu (`RECENTER L3`, `ADD MARKER C`): sondaki en çok 2 kısa simge okuması atılır. */
    fun isMapButton(line: String): Boolean {
        val words = GameWords.words(cleanMenuLine(line).lowercase()).toMutableList()
        var dropped = 0
        while (words.size >= 2 && dropped < 2 && words.last().trim('(', ')', '[', ']', '{', '}', '<', '>').length <= 2) { words.removeAt(words.lastIndex); dropped++ }
        return words.joinToString(" ") in MAP_BUTTONS
    }
}

/**
 * Sol üst ipucu kutusu (NinoCore `Corners.topLeftLines` / `topLeftElement`, okuma-hatti §12.3): karenin sol üstündeki
 * (x < 0,40, y < 0,48) yatay satırlar bloklara ayrılır, en çok sözcüklü blok alınır (en az 4 sözcük ya da işaretle
 * başlayan 2). Menü sütunu (`Map / Game / Store`) ve harita listesi sayılmaz. Çeviri koyu buzlu kutuda, oyunun
 * kutusunun hemen altında.
 */
object TopLeftHint {
    val BOX = LiveBox(0.0, 0.0, 0.40, 0.48)
    private val MENU_WORDS = setOf(
        "map", "brief", "progress", "settings", "stats", "gallery", "online", "inventory", "store", "help", "photo studio",
        "game", "journal", "options", "wardrobe", "outfits", "missions", "show text", "hide text", "flip", "put back",
        "rotate", "inspect", "examine", "read",
    )
    private val SHOP_WORDS = setOf("speed", "acceleration", "handling", "rating", "upgrade", "performance", "respray", "purchase", "owned", "braking", "armor", "armour")
    private val MAP_HEADINGS = setOf("OPTIONAL", "STORY", "SIDE", "COMPLETED", "ACTIVITIES")

    private fun boxWords(t: String) = t.split(Regex("[^\\p{L}'’]+")).count { it.length >= 2 }

    fun lines(all: List<LiveLine>): List<LiveLine> {
        val horizontal = all.filter { l ->
            val b = l.box ?: return@filter false
            b.right <= BOX.right + 0.02 && b.bottom <= BOX.bottom && b.width * 16 / 9 > b.height * 1.2 && GameWords.letters(l.text) >= 3
        }.sortedBy { it.box!!.top }
        val mh = GameWords.median(horizontal.map { it.box!!.height }) ?: 0.0
        val blocks = ArrayList<ArrayList<LiveLine>>()
        for (l in horizontal) {
            val last = blocks.lastOrNull()
            if (last != null) {
                val u = last.map { it.box!! }.reduce(LiveBox::union); val b = l.box!!
                if (b.top - last.last().box!!.bottom < 1.8 * mh && minOf(b.right, u.right) > maxOf(b.left, u.left)) { last += l; continue }
            }
            blocks += arrayListOf(l)
        }
        val best = blocks.maxByOrNull { bl -> bl.sumOf { boxWords(it.text) } } ?: return emptyList()
        val words = best.sumOf { boxWords(it.text) }
        val marker = best[0].text.firstOrNull()?.let { !(it.isLetterOrDigit() || it in "\"'“‘([") } ?: false
        if (!(words >= 4 || (words >= 2 && marker))) return emptyList()
        if (isMapList(best) || isMenuScreen(best.map { it.text })) return emptyList()
        return best
    }

    fun isMenuScreen(lines: List<String>): Boolean {
        val cleaned = lines.map { TopRightNotice.cleanMenuLine(it).lowercase() }
        if (cleaned.count { it in MENU_WORDS } >= 2) return true
        if (cleaned.count { c -> GameWords.keyWords(c).any { it in SHOP_WORDS } } >= 2) return true
        return cleaned.any { c -> GameWords.keyWords(c).toSet().intersect(setOf("map", "brief", "progress")).size >= 2 }
    }

    fun isMapList(lines: List<LiveLine>): Boolean =
        lines.any { l -> !GameWords.hasLower(l.text) && l.text.trim() in MAP_HEADINGS } || lines.count { it.text.startsWith("◆") || it.text.startsWith("♦") } >= 2

    /** Çevrilecek mi: küçük harfli ve en az 3 gerçek sözcük (tabela ve kısa yazı çevrilmez). */
    fun translatable(text: String) = GameWords.hasLower(text) && GameWords.words(text).count { w -> w.count { it.isLetter() } >= 2 } >= 3

    fun element(lines: List<LiveLine>, translation: String, icons: List<com.ninotranslator.core.link.LinkIcon> = emptyList()): GameElement? {
        val b = lines.mapNotNull { it.box }.reduceOrNull(LiveBox::union) ?: return null
        val h = GameWords.median(lines.mapNotNull { it.box?.height }) ?: 0.03
        val lh = minOf(maxOf(h, 0.026), 0.04) * 0.95
        val right = maxOf(b.right + 0.01, b.left + 0.22)
        val left = b.left - 0.006
        val text = GameWords.withoutIcons(translation).ifEmpty { return null }
        val rows = GameWords.lineCount(text, right - left, lh, 0.5)
        val height = lh * rows * 1.25 + 0.02
        val top = minOf(1 - height - 0.01, b.bottom + 0.012)
        val used = com.ninotranslator.core.link.IconPlaceholders.ids(text).toSet()
        return GameElement.darkFrost(GameElement.CORNER, "top-left", LiveBox(left, top, right, top + height), text, lh).copy(icons = icons.filter { it.id in used })
    }
}

/**
 * Seçim menüsü (NinoCore `Hints.choiceRows`; `LUCIA` / `△ SPLIT UP & TAKE` / `□ SLOW DOWN` / `✕ PULL OVER`): alt alta,
 * aynı solda en az 2 satır; her biri baştaki tuş simgesi kırıntısı + 1–3 büyük harfli sözcük. Satırın simgesiz metni ve
 * yalnız yazıyı kapsayan kutusu döner; çeviri yazının üstüne oturur, simge görünür kalır.
 */
object ChoiceMenu {
    private val NAVIGATION = setOf(
        "back", "select", "exit", "close", "confirm", "cancel", "ok", "accept", "continue", "skip", "zoom", "rotate",
        "scroll", "navigate", "change", "toggle", "view", "rev", "buy", "equip",
    )
    private val SHOULDER = setOf("l1", "l2", "l3", "r1", "r2", "r3")

    fun rows(lines: List<LiveLine>): List<LiveLine> {
        val marked = ArrayList<LiveLine>()
        val all = ArrayList<LiveLine>()
        for (l in lines) {
            val b = l.box ?: continue
            val parts = GameWords.hintParts(l.text).toMutableList()
            var lead = 0
            while (parts.size > 1 && (parts[0].length == 1 || parts[0].none { it.isLetter() })) { lead += parts[0].length + 1; parts.removeAt(0) }
            if (parts.size >= 2 && parts.last().length <= 2) parts.removeAt(parts.lastIndex)
            val words = parts.filter { it != "&" }
            if (words.size !in 1..3 || !words.all(GameWords::isUpperWord) || words.none { it.length >= 3 }) continue
            val total = maxOf(1, l.text.length).toDouble()
            val text = parts.joinToString(" ")
            if (lead == 0) {
                // Simgesiz okunan satır (ML Kit simgeyi okumadı): kutu yazının kendisi.
                if (l.text.any { it.isDigit() || it.isLowerCase() } || TopRightNotice.isMapButton(text)) continue
                all += LiveLine(text, b)
                continue
            }
            // Simge kabaca satır boyunda bir karedir (16:9 karede genişliği boy × 9/16).
            val left = maxOf(b.left + b.width * lead / total, b.left + b.height * 9 / 16 * 1.1)
            val right = minOf(b.right, left + b.width * (text.length + 1) / total)
            marked += LiveLine(text, LiveBox(left, b.top, right, b.bottom))
            all += marked.last()
        }
        longestRun(marked, tolerance = 0.02, equalRows = false).takeIf { it.size >= 2 }?.let { return it }
        // Simgesiz seçim menüsü: satır düzeninden (aynı solda, eşit boy ve aralıkla 2–4 kısa büyük harfli satır).
        val run = longestRun(all, tolerance = 0.012, equalRows = true)
        return if (isMenuLayout(run, all)) run else emptyList()
    }

    /** Alt alta ve aynı solda olan en uzun dizi. [equalRows]: satır boyları da benzer (başlık `LUCIA` katılmaz). */
    private fun longestRun(rows: List<LiveLine>, tolerance: Double, equalRows: Boolean): List<LiveLine> {
        var best = emptyList<LiveLine>()
        var run = ArrayList<LiveLine>()
        for (r in rows.sortedBy { it.box!!.top }) {
            val p = run.lastOrNull()?.box; val b = r.box!!
            val sameHeight = !equalRows || p == null || b.height / p.height in 0.75..1.34
            if (p != null && !(kotlin.math.abs(b.left - p.left) < tolerance && b.top - p.bottom < 1.5 * p.height && b.top > p.top && sameHeight)) {
                if (run.size > best.size) best = run
                run = ArrayList()
            }
            run += r
        }
        if (run.size > best.size) best = run
        return best
    }

    /**
     * Simgesiz menü düzeni: 2–4 satır; ekranın sağ yarısında, üstten 0,35 ile 0,82 arasında (altyazı, görev şeridi ve
     * sağ üst bilgiler dışarıda); satır aralıkları eşit (en büyük ile en küçük fark ≤ satır boyunun yarısı); dizinin
     * hemen üstünde ya da altında aynı solda başka büyük harfli satır yok (uzun menü listesi değil).
     */
    private fun isMenuLayout(run: List<LiveLine>, all: List<LiveLine>): Boolean {
        if (run.size !in 2..4) return false
        val boxes = run.map { it.box!! }
        val u = boxes.reduce(LiveBox::union)
        if (u.left < 0.45 || u.top < 0.35 || u.bottom > 0.82) return false
        val h = GameWords.median(boxes.map { it.height }) ?: return false
        val pitches = boxes.zipWithNext { a, b -> b.top - a.top }
        if (pitches.max() - pitches.min() > 0.5 * h) return false
        val pitch = pitches.average()
        return all.none { o -> o !in run && o.box!!.height / h in 0.75..1.34 && kotlin.math.abs(o.box.left - u.left) < 0.02 && (kotlin.math.abs(o.box.top - (u.top - pitch)) < 0.5 * h || kotlin.math.abs(o.box.top - (boxes.last().top + pitch)) < 0.5 * h) }
    }

    /** Karşılaştırma anahtarı: 1 karakterlikler ve `l1–r3` atılır. */
    fun key(text: String) = GameWords.keyWords(text).filter { it.length > 1 && it !in SHOULDER }.joinToString(" ")

    /** Satırın çevirisi yazının üstüne (simge solda görünür kalır). Yalnız gezinme sözcükleriyse null. */
    fun element(row: LiveLine, translation: String): GameElement? {
        val b = row.box ?: return null
        val text = GameWords.withoutIcons(translation)
        if (text.isEmpty() || NAVIGATION.containsAll(GameWords.keyWords(text))) return null
        val h = b.height
        val width = maxOf(b.width + 0.008, minOf(0.4, text.length * h * 0.5 * 9 / 16 + 0.016))
        val box = LiveBox(b.left - 0.001, b.top - 0.004, minOf(1.0, b.left - 0.001 + width), b.bottom + 0.004)
        return GameElement(GameElement.HINT, "hint:" + key(row.text), box, text, h)
    }
}

/** Seçim menüsü satırlarının çeviri hafızası; aynı satırın kutusu az oynarsa eski öğe kalır. */
class ChoiceWatcher(private val memorySize: Int = 60) {
    private val memory = LinkedHashMap<String, String>()
    private val shown = HashMap<String, GameElement>()
    private val translating = HashSet<String>()

    /** Çevrilmemiş ve çevrilmekte olmayan satırlar (çağıran çevirip [translated]'a verir). */
    @Synchronized fun unknown(rows: List<LiveLine>): List<LiveLine> =
        rows.filter { ChoiceMenu.key(it.text) !in memory && ChoiceMenu.key(it.text) !in translating }.also { l -> l.forEach { translating += ChoiceMenu.key(it.text) } }

    @Synchronized fun translated(row: LiveLine, translation: String?) {
        val k = ChoiceMenu.key(row.text)
        translating -= k
        if (translation.isNullOrBlank()) return
        memory.remove(k); memory[k] = translation
        while (memory.size > memorySize) memory.remove(memory.keys.first())
    }

    /** Çevirisi bilinen satırların öğeleri. */
    @Synchronized fun elements(rows: List<LiveLine>): List<GameElement> = rows.mapNotNull { r ->
        val k = ChoiceMenu.key(r.text)
        val e = memory[k]?.let { ChoiceMenu.element(r, it) } ?: return@mapNotNull null
        val keep = if (e.near(shown[k])) shown[k]!! else e
        shown[k] = keep
        keep
    }

    @Synchronized fun reset() { shown.clear(); translating.clear() }
}

/**
 * Oyunun renkli (pembe) vurguladığı sözcükler (NinoCore `Accent`; GTA 6 görev şeridi): satır kutusunun her
 * sütununda pembe ve yazı (parlak) noktalar sayılır, sözcüklerin yeri harf sayısıyla kestirilir; pembe/yazı oranı
 * ≥ 0,4 olan sözcük vurguludur. Çeviride karşılığı `⟦…⟧` ile işaretlenir (TV ve telefon pembe çizer).
 */
object Accent {
    private val TR = Locale("tr", "TR")

    /** GTA 6 pembesi ≈ (255, 95, 178); kırmızı/turuncu ve beyaz sayılmaz. */
    fun isAccent(rgb: Int): Boolean {
        val r = (rgb shr 16) and 0xFF; val g = (rgb shr 8) and 0xFF; val b = rgb and 0xFF
        return r >= 160 && r - g >= 60 && b - g >= 15
    }

    /** Satırın vurgulu ifadeleri. [image] karenin [imageRegion] kısmı; satır kutusu kareye göre. */
    fun phrases(line: LiveLine, image: RgbImage, imageRegion: LiveRegion = LiveRegion.FULL): List<String> {
        val b = imageRegion.fromFrame(line.box ?: return emptyList())
        val x0 = kotlin.math.floor(b.left * image.width).toInt().coerceIn(0, image.width)
        val y0 = kotlin.math.floor(b.top * image.height).toInt().coerceIn(0, image.height)
        val x1 = kotlin.math.ceil(b.right * image.width).toInt().coerceIn(0, image.width)
        val y1 = kotlin.math.ceil(b.bottom * image.height).toInt().coerceIn(0, image.height)
        if (x1 - x0 < 4 || y1 - y0 < 2) return emptyList()
        val crop = RgbImage(x1 - x0, y1 - y0)
        for (y in y0 until y1) for (x in x0 until x1) crop.pixels[(y - y0) * crop.width + (x - x0)] = image.rgb(x, y)
        return phrases(line.text, crop)
    }

    /** [pixels]: yalnız satırın kutusu. */
    fun phrases(text: String, pixels: RgbImage): List<String> {
        val words = GameWords.words(text)
        if (words.isEmpty() || pixels.width <= 0) return emptyList()
        val accent = IntArray(pixels.width); val ink = IntArray(pixels.width)
        for (x in 0 until pixels.width) for (y in 0 until pixels.height) {
            val c = pixels.rgb(x, y)
            if (isAccent(c)) { accent[x]++; ink[x]++ } else if (pixels.luma(x, y) >= 170) ink[x]++
        }
        if (accent.sum() < 3) return emptyList()
        // Sözcüklerin yeri: harf başına 1, boşluk 0,45 pay.
        val weights = words.map { it.length.toDouble() }
        val total = weights.sum() + 0.45 * (words.size - 1)
        val marked = ArrayList<Boolean>()
        var start = 0.0
        for (w in weights) {
            val a = kotlin.math.floor(start / total * pixels.width).toInt()
            val b = minOf(pixels.width, kotlin.math.ceil((start + w) / total * pixels.width).toInt())
            var acc = 0; var all = 0
            for (x in a until b) { acc += accent[x]; all += ink[x] }
            marked += all > 0 && acc.toDouble() / all >= 0.4
            start += w + 0.45
        }
        val out = ArrayList<String>(); var cur = ArrayList<String>()
        for ((i, w) in words.withIndex()) {
            if (marked[i]) cur += w else if (cur.isNotEmpty()) { out += cur.joinToString(" "); cur = ArrayList() }
        }
        if (cur.isNotEmpty()) out += cur.joinToString(" ")
        return out.map { it.trim { c -> isPunct(c) } }.filter { GameWords.letters(it) >= 2 }
    }

    private fun stem(w: String) = w.filter { it.isLetter() }.lowercase(TR)

    /**
     * [translation] içinde [term]ün (vurgulu ifadenin çevirisi) karşılığını `⟦…⟧` ile sarar; yoksa null. Eşleme kök
     * ile: kısa (≤ 3 harf) sözcük tam, uzun sözcük en az 4 ortak baş harf (`liman` ~ `Limanlara`).
     */
    fun mark(translation: String, term: String): String? {
        // Tuş simgesi yer tutucuları (`⟦T1⟧`) vurgu işareti değildir: korunur.
        val ids = com.ninotranslator.core.link.IconPlaceholders.ids(translation)
        var hidden = translation
        for (id in ids) hidden = hidden.replace("⟦$id⟧", "\uE000${id.drop(1)}\uE001")
        return markPlain(hidden, term)?.let { m -> ids.fold(m) { t, id -> t.replace("\uE000${id.drop(1)}\uE001", "⟦$id⟧") } }
    }

    private fun markPlain(translation: String, term: String): String? {
        val clean = translation.replace("⟦", "").replace("⟧", "")
        val termStems = GameWords.words(term).map(::stem).filter { it.isNotEmpty() }
        if (termStems.isEmpty()) return null
        val words = GameWords.words(clean).toMutableList()
        fun matches(w: String): Boolean {
            val s = stem(w)
            if (s.isEmpty()) return false
            return termStems.any { t ->
                if (t.length <= 3 || s.length <= 3) t == s else {
                    val common = t.zip(s).takeWhile { (x, y) -> x == y }.size
                    common >= minOf(t.length, 4) && common >= minOf(t.length, s.length) - 2
                }
            }
        }
        val hits = words.indices.filter { matches(words[it]) }
        val first = hits.firstOrNull() ?: return null
        val last = hits.last()
        if (last - first >= termStems.size + 1) return null
        // Noktalama işaretin dışında kalır.
        val lead = words[first].takeWhile { !it.isLetterOrDigit() }
        words[first] = lead + "⟦" + words[first].drop(lead.length)
        val tail = words[last].takeLastWhile { !it.isLetterOrDigit() }
        words[last] = words[last].dropLast(tail.length) + "⟧" + tail
        return words.joinToString(" ")
    }

    private fun isPunct(c: Char): Boolean = when (Character.getType(c).toByte()) {
        Character.CONNECTOR_PUNCTUATION, Character.DASH_PUNCTUATION, Character.START_PUNCTUATION, Character.END_PUNCTUATION,
        Character.INITIAL_QUOTE_PUNCTUATION, Character.FINAL_QUOTE_PUNCTUATION, Character.OTHER_PUNCTUATION -> true
        else -> false
    }
}
