// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import com.ninotranslator.core.reading.TextSimilarity
import java.util.Locale
import kotlin.math.abs

/** Harita kartı (okuma.md 10; yalnız GTA 6). Kutular kareye göre (0–1). */
data class MapCardText(
    val title: String?, val sentences: List<String>, val box: LiveBox,
    /** Kartın altındaki emir satırı (`OPEN BUCKME`; baştaki tuş simgesi kırıntısı atılmış). Anahtara girmez. */
    val command: String? = null,
    /** Emir satırının kutusu (kare oranı). */
    val commandBox: LiveBox? = null,
    /** Emir satırının başında simge yerine okunan kırıntı (`)`, `>`, `A`): orada bir tuş simgesi vardır. */
    val commandCrumb: String? = null,
    /**
     * Kartın alt satırları (NinoCore `MapCard.stats`): `GOAL` / `$7,000 / $100,000`, `SECURITY` / `LOW`, `FEATURES`;
     * etiket ve aynı hizadaki sağ değer. Emir satırı ([command]) bunlara girmez. Anahtara girmez.
     */
    val stats: List<MapCardStat> = emptyList(),
) {
    /** Kart hafızası anahtarı. */
    val key: String get() = LiveText.key((listOfNotNull(title) + sentences).joinToString(" "))

    /** Alt satırların okunan biçimi (değeri eksik okunan kart ayrı çevrilir; NinoCore `memoryKey`). */
    val statsKey: String get() = stats.joinToString(",") { LiveText.key(it.label) + if (it.value == null) "" else "=" }

    /** Kartın ne kadar eksiksiz okunduğu (alt satır + değer sayısı; NinoCore `statsScore`). */
    val statsScore: Int get() = stats.size + stats.count { it.value != null } + (if (command != null) 1 else 0)

    /** Yazıların tamamının kutusu: başlık, cümleler, alt satırlar ve emir satırı (çerçeve ve yer için). */
    val fullBox: LiveBox get() = (listOf(box) + stats.flatMap { listOfNotNull(it.box, it.valueBox) } + listOfNotNull(commandBox)).reduce(LiveBox::union)
}

/** Harita kartının alt satırı: büyük harfli etiket ve (varsa) sağdaki değer. Kutular kareye göre. */
data class MapCardStat(val label: String, val value: String? = null, val box: LiveBox? = null, val valueBox: LiveBox? = null)

object MapCards {
    /** Okunan kısım: karenin üst 0.03'ünden alt 0.95'ine. */
    val READ_REGION = LiveRegion(0.03, 0.95, 0.0, 1.0)
    const val NORMAL_INTERVAL_MS = 2_000L
    const val MAP_INTERVAL_MS = 1_500L
    const val MAP_FAST_AFTER_MS = 10_000L
    const val MEMORY = 200

    private val DISTANCE = Regex("\\b\\d+(?:[.,]\\d+)?\\s?(?:km|mi|m|ft|yd)\\b", RegexOption.IGNORE_CASE)
    private val PLACE = listOf("customs", "store", "shop", "bar", "club", "motel", "hotel", "diner", "garage", "ammu", "station",
        "market", "liquor", "pawn", "salon", "tattoo", "barber", "bank", "casino", "restaurant", "cafe", "gym", "dealership",
        "autos", "motors", "pharmacy", "clinic", "hospital", "boutique", "mart", "burger", "pizza", "taco")
    private val FIXES = listOf("işaretli fatura" to "işaretli banknot", "narkotik" to "uyuşturucu", "Narkotik" to "Uyuşturucu")

    /** Uzaklık etiketleri ve baştaki simgeler temizlenir. */
    fun cleanLine(s: String): String = DISTANCE.replace(s, " ").trimStart { !it.isLetterOrDigit() && it != '"' && it != '\'' }
        .replace(Regex("\\s+"), " ").trim()

    private fun isSentence(s: String) = LiveText.tokens(s).size >= 3 && s.count { it.isLowerCase() } >= 6
    private fun isUpperTitle(s: String) = s.any { it.isLetter() } && s.filter { it.isLetter() }.all { it.isUpperCase() }

    /** Kartı bulur; gösterilmeyecekse null. */
    fun find(lines: List<LiveLine>): MapCardText? {
        val ls = lines.filter { it.box != null && it.box.left >= 0.30 }
            .map { it.copy(text = cleanLine(it.text)) }.filter { it.text.isNotEmpty() }.sortedBy { it.box!!.top }
        val startIdx = ls.indexOfFirst { isSentence(it.text) }
        if (startIdx < 0) return null
        val first = ls[startIdx]
        val fb = first.box!!
        val body = arrayListOf(first)
        for (l in ls.drop(startIdx + 1)) {
            val p = body.last().box!!; val b = l.box!!
            if (b.top - p.bottom > 1.2 * p.height || kotlin.math.abs(b.left - fb.left) > 0.03 || !isSentence(l.text) && l.text.count { it.isLowerCase() } < 3) break
            body += l
        }
        val above = ls.getOrNull(startIdx - 1)?.takeIf { a ->
            val b = a.box!!
            isUpperTitle(a.text) && fb.top - b.bottom < 1.5 * fb.height && kotlin.math.abs(b.left - fb.left) < 0.05
        }
        val box = (listOfNotNull(above) + body).map { it.box!! }.reduce(LiveBox::union)
        val sentences = body.map { it.text }
        val found = commandLine(lines, body.last().box!!, fb.left)
        val all = stats(ls, lines, box, above?.box?.left ?: fb.left)
        // Emir satırı alt satırlardan biridir; değeri olan satır (`TAKE VALUE … $100`) etikettir, emir değil.
        val cmdStat = found?.let { (c, _) -> all.firstOrNull { s -> s.box != null && abs(s.box.top - c.box!!.top) < 0.004 && abs(s.box.bottom - c.box.bottom) < 0.004 } }
        val cmd = if (cmdStat?.value != null) null else found
        val stats = if (cmd == null) all else all.filter { it !== cmdStat }
        val card = MapCardText(above?.text, sentences, box, cmd?.first?.text, cmd?.first?.box, cmd?.second, stats)
        return card.takeIf { shows(it) }
    }

    /**
     * Kartın cümlelerinin altındaki büyük harfli etiket satırları ve aynı hizadaki sağ değerleri (NinoCore
     * `MapCardFinder.findStats`): `GOAL … $7,000 / $100,000`, `SECURITY … LOW`. Etiket kartın solunda (0,06 içinde),
     * küçük harfsiz, en az 3 harf, kısa; satırlar arası boşluk 0,06'yı aşınca ya da harita tuşunda biter. Değer rakam
     * içermeli ya da en az 3 harf olmalı. En çok 6.
     */
    fun stats(rows: List<LiveLine>, lines: List<LiveLine>, card: LiveBox, left: Double): List<MapCardStat> {
        val out = ArrayList<MapCardStat>()
        var lastBottom = card.bottom
        for (r in rows) {
            // Satırın başından silinen uzaklık/simge (`322 m FEATURES`): sol kenar silinen pay kadar sağa kayar.
            val raw = lines.firstOrNull { it.box == r.box }?.text?.trim()
            val rb = r.box?.let { b -> if (raw != null && raw.length > r.text.length && raw.endsWith(r.text)) b.copy(left = b.left + b.width * (raw.length - r.text.length) / raw.length) else b } ?: continue
            if (rb.top < card.bottom - 0.005) continue
            if (rb.top - lastBottom > 0.06) break
            if (abs(rb.left - left) >= 0.06 || GameWords.letters(r.text) < 3 || GameWords.hasLower(r.text) || rb.right >= left + 0.25) continue
            if (TopRightNotice.isMapButton(r.text)) break
            val mid = rb.midY
            val value = lines.mapNotNull { l ->
                val lb = l.box ?: return@mapNotNull null
                if (lb.left <= rb.right + 0.02 || lb.right > card.right + 0.05 || lb.top - 0.01 > mid || lb.bottom + 0.01 < mid) return@mapNotNull null
                val t = statValue(l.text) ?: return@mapNotNull null
                t to lb
            }.minByOrNull { it.second.left }
            out += MapCardStat(r.text.replace(Regex("\\s+"), " ").trim(), value?.first, rb, value?.second)
            lastBottom = rb.bottom
            if (out.size >= 6) break
        }
        return out
    }

    /** Değer satırı (`$7,000 / $100,000 b`): sondaki tek harfli simge kırıntısı atılır; rakamsız ve 3 harften kısaysa null. */
    fun statValue(raw: String): String? {
        val w = GameWords.words(raw).toMutableList()
        if (w.size >= 2 && w.last().length == 1 && w.last()[0].isLetter() && w.dropLast(1).any { t -> t.any { it.isDigit() } }) w.removeAt(w.lastIndex)
        val t = w.joinToString(" ")
        return t.takeIf { it.any { c -> c.isDigit() } || GameWords.letters(it) >= 3 }
    }

    /** Alt satır değeri çevrilir mi? Rakam ya da para içermeyen, harfli değerler (`LOW`). */
    fun translatableValue(v: String) = v.none { it.isDigit() || it == '$' } && GameWords.letters(v) >= 3

    /** `TAKE VALUE` → `Take Value` (çevirmene giden etiket). */
    fun titleCase(s: String): String = GameWords.words(s).joinToString(" ") { w -> w.lowercase(EN).replaceFirstChar { it.uppercase(EN) } }

    /** Çevirmene giden parçalar: başlık (mekân adı değilse), cümleler, alt satırların etiket ve harfli değerleri, emir satırı. */
    class CardParts(val title: String?, val sentences: List<String>, val stats: List<Pair<String, String?>>, val command: String?) {
        val all: List<String> get() = (listOfNotNull(title) + sentences + stats.flatMap { listOfNotNull(it.first, it.second) } + listOfNotNull(command)).distinct()
    }

    fun parts(c: MapCardText): CardParts {
        val title = c.title?.takeIf { !isPlaceName(it) }?.let { if (isCommand(it)) sentenceCase(it, c.sentences) else it }
        // Değerli alt satır etikettir (`TAKE VALUE … $100`), emir değil; değersiz emir (`OPEN …`) cümle düzeninde.
        val stats = c.stats.map { s ->
            val label = if (s.value == null && isCommand(s.label)) sentenceCase(s.label, c.sentences) else titleCase(s.label)
            label to s.value?.takeIf(::translatableValue)?.let(::titleCase)
        }
        return CardParts(title, c.sentences, stats, c.command?.let { sentenceCase(it, c.sentences) })
    }

    /**
     * Çevirilerden kartın metni (NinoCore `MapCardWatcher.translate`): başlık, cümleler (tek satır), alt satırlar
     * (`HEDEF: $7,000 / $100,000`, `GÜVENLİK: DÜŞÜK`), emir satırı. [got] parça → çeviri; başlık ya da cümle eksikse null.
     * Çevrilmeyen alt satır özgün yazısıyla kalır. [commandIcon] emir satırının simge yer tutucusu (`⟦T1⟧`).
     */
    fun compose(c: MapCardText, p: CardParts, got: Map<String, String?>, languageCode: String, commandIcon: String? = null): String? {
        if (p.title != null && got[p.title] == null) return null
        if (p.sentences.any { got[it] == null }) return null
        val names = properNames((listOfNotNull(c.title, c.command) + c.stats.map { it.label }).joinToString(" "), c.sentences)
        fun upper(part: String?, original: String): String {
            val v = part?.let { got[it] }
            return if (v == null || LiveText.key(v) == LiveText.key(part)) original else upper(dropPeriod(fix(v)), names, languageCode)
        }
        val titleOut = c.title?.let { t -> if (p.title == null) t else upper(p.title, t) }
        val body = p.sentences.joinToString(" ") { fix(got[it]!!) }
        val stats = c.stats.mapIndexed { i, s ->
            val (lp, vp) = p.stats[i]
            val label = got[lp]?.let { upper(dropPeriod(it), names, languageCode) } ?: s.label
            val v = s.value ?: return@mapIndexed label
            label + ": " + (vp?.let { got[it] }?.let { upper(dropPeriod(it), names, languageCode) } ?: v)
        }
        var cmd = c.command?.let { upper(p.command, it) }
        if (cmd != null && commandIcon != null) cmd = "$commandIcon $cmd"
        return (listOfNotNull(titleOut, body) + stats + listOfNotNull(cmd)).joinToString("\n")
    }

    /** Gösterilmeyen kartlar: Türkçe harf (PS5 bildirimi); başlıksız ve 6 sözcükten kısa; başlıksız sağ üstte; üstü 0.1'den yukarıda. */
    fun shows(c: MapCardText): Boolean {
        val all = (listOfNotNull(c.title) + c.sentences).joinToString(" ")
        if (LiveText.hasTurkishLetters(all)) return false
        if (c.title == null && LiveText.tokens(c.sentences.joinToString(" ")).size < 6) return false
        if (c.title == null && c.box.left > 0.6 && c.box.top < 0.32) return false
        if (c.box.top < 0.1) return false
        // Altyazı bandı (alt kısım, yatayda ortalı): GTA'nın kendi altyazısı kart sanılıp ortada ikinci kez çiziliyordu
        // (4.5.4 "çift altyazı" ekran görüntüleri e2022065, f4da6dcb). Gerçek kartlar ekranın ortasında, alt kenarı ~0.61.
        if (c.title == null && inSubtitleBand(c.box)) return false
        return true
    }

    /** Alt altyazı bandı: üstü [SUBTITLE_BAND_TOP] altında ve yatayda ortalı. */
    fun inSubtitleBand(b: LiveBox): Boolean = b.top >= SUBTITLE_BAND_TOP && abs(b.midX - 0.5) < 0.12

    const val SUBTITLE_BAND_TOP = 0.70

    /**
     * Kart aranmadan önce altyazı satırları atılır: altyazı okuyucusunun kutularıyla dikeyde yarıdan çok örtüşen ya da
     * metni altyazının metniyle aynı/benzer satır. Altyazı okuyucusu satırı aldıysa harita okuyucusu ikinci kez çizmez.
     */
    fun withoutSubtitle(lines: List<LiveLine>, subtitleBoxes: List<LiveBox>, subtitleTexts: List<String>): List<LiveLine> {
        val keys = subtitleTexts.map { LiveText.key(it) }.filter { it.isNotEmpty() }
        if (subtitleBoxes.isEmpty() && keys.isEmpty()) return lines
        return lines.filterNot { l ->
            val b = l.box
            val boxHit = b != null && subtitleBoxes.any { s ->
                val overlap = minOf(b.bottom, s.bottom) - maxOf(b.top, s.top)
                overlap > 0.5 * b.height && minOf(b.right, s.right) > maxOf(b.left, s.left)
            }
            val k = LiveText.key(l.text)
            val textHit = k.length >= 8 && keys.any { s -> s.contains(k) || k.contains(s) || TextSimilarity.ratioOfKeys(k, s) >= 0.8 }
            boxHit || textHit
        }
    }

    /**
     * Kartın altındaki emir satırı (NinoCore 5990f11 `△ OPEN BUCKME`): gövdenin altında (0,2 içinde), aynı solda,
     * büyük harfli, emirle başlayan, rakamsız, en çok 5 sözcük. Baştaki simge kırıntısı (tek harf ya da harfsiz
     * işaret) atılır ve ayrıca döner.
     */
    fun commandLine(lines: List<LiveLine>, bodyBottom: LiveBox, left: Double): Pair<LiveLine, String?>? {
        for (l in lines.filter { it.box != null }.sortedBy { it.box!!.top }) {
            val b = l.box!!
            if (b.top < bodyBottom.bottom - 0.002 || b.top - bodyBottom.bottom > 0.2 || kotlin.math.abs(b.left - left) > 0.04) continue
            val words = GameWords.words(l.text).toMutableList()
            var crumb: String? = null
            if (words.size >= 2 && (words[0].length == 1 && words[0][0].isLetter() || words[0].length <= 2 && words[0].none { it.isLetter() }) &&
                MISSION_VERBS.contains(words[1].lowercase())) crumb = words.removeAt(0)
            val text = words.joinToString(" ")
            if (words.size !in 1..5 || text.any { it.isDigit() || it == '$' } || !isUpperTitle(text) || !isCommand(text)) continue
            val shift = if (crumb == null) 0.0 else b.width * (crumb.length + 1) / maxOf(1, l.text.length)
            return LiveLine(text, b.copy(left = b.left + shift)) to crumb
        }
        return null
    }

    /** Görev başlıklarının ve kısa komut satırlarının baştaki İngilizce fiilleri (`ROB VICKI'S BOSS`, `OPEN BUCKME`). */
    val MISSION_VERBS: Set<String> = setOf(
        "rob", "hit", "meet", "check", "search", "save", "find", "steal", "buy", "sell", "go", "get", "take", "kill",
        "follow", "chase", "deliver", "drive", "collect", "visit", "help", "escape", "call", "talk", "return", "pick",
        "join", "open", "use", "head", "bring", "investigate", "explore", "win", "complete", "start", "play", "look",
        "track", "protect", "defend", "destroy", "clear", "hunt", "catch", "rescue", "break", "stop", "lose", "hide",
        "prepare", "plan", "scope", "earn", "pay", "eat", "work", "train", "fix", "enter", "leave", "reach", "retrieve",
        "recover", "ride", "race", "wait", "watch", "text", "answer", "invite", "shop", "hold", "press", "prep",
        "case", "grab", "ditch", "evade", "lure", "kidnap", "hack", "dig", "fish", "learn", "set", "keep", "give",
    )

    /** Başlık emirle mi başlıyor (`Rob`, `Check out`, `Search for`)? */
    fun isCommand(title: String): Boolean = GameWords.words(title).firstOrNull()?.lowercase()?.trim { !it.isLetterOrDigit() } in MISSION_VERBS

    /** Büyük harfle yazılmış bilinen adların doğru yazımı (`BUCKME` → `BuckMe`). */
    private val KNOWN_NAMES = mapOf("buckme" to "BuckMe", "rydeme" to "RydeMe", "lifeinvader" to "LifeInvader")
    private val FUNCTION_WORDS = setOf(
        "a", "an", "the", "for", "of", "to", "in", "on", "at", "with", "and", "or", "from", "by", "up", "out", "into",
        "off", "over", "down", "around", "about", "your", "my", "her", "his", "their", "our", "some", "all", "back",
    )
    private val EN = Locale.US
    private val TR = Locale.forLanguageTag("tr-TR")

    private fun bare(w: String): String {
        var t = w.lowercase(EN)
        if (t.endsWith("'s") || t.endsWith("’s")) t = t.dropLast(2)
        return t.trim { !it.isLetterOrDigit() }
    }

    private fun endsSentence(w: String) = w.trimEnd('"', '\'', '”', '’', ')').let { it.endsWith('.') || it.endsWith('!') || it.endsWith('?') || it.endsWith('…') }

    /**
     * Kartın özel adları: cümle ortasında büyük harfle geçenler, başlıkta iyelikli olanlar (`VICKI'S`), cümle başında
     * geçip başlıkta da bulunanlar (`Vicki wants…`) ve bilinen adlar. Küçük harfle.
     */
    fun properNames(title: String, context: List<String>): Set<String> {
        val proper = HashSet<String>()
        val titleWords = GameWords.words(title).map(::bare).toSet()
        for (s in context) {
            val ws = GameWords.words(s)
            for ((i, w) in ws.withIndex()) {
                if (w.firstOrNull()?.isUpperCase() != true) continue
                val b = bare(w)
                if (i > 0 && !endsSentence(ws[i - 1])) proper += b
                else if (b in titleWords && b !in MISSION_VERBS) proper += b
            }
        }
        for (w in GameWords.words(title)) {
            val l = w.lowercase(EN)
            if (l.endsWith("'s") || l.endsWith("’s")) proper += bare(l.dropLast(2))
            if (bare(l) in KNOWN_NAMES) proper += bare(l)
        }
        proper -= ""
        return proper
    }

    /**
     * Başlığı cümle düzenine getirir (`ROB VICKI'S BOSS` → `Rob Vicki's boss`): ilk sözcük ve kartın özel adları büyük,
     * kartta küçük harfle geçen sözcükler ve bağlaçlar küçük; bilinen adlar kendi yazımıyla (`Open BuckMe`).
     */
    fun sentenceCase(title: String, context: List<String>): String {
        val proper = properNames(title, context)
        val lower = HashSet<String>()
        for (c in context) for (w in GameWords.words(c)) if (w.firstOrNull()?.isLowerCase() == true) lower += bare(w)
        return GameWords.words(title).withIndex().joinToString(" ") { (i, w) ->
            val low = w.lowercase(EN)
            val b = bare(low)
            KNOWN_NAMES[b]?.let { return@joinToString it + low.drop(b.length) }
            val small = b in FUNCTION_WORDS || (b in lower && b !in proper)
            if (i == 0 || !small) low.replaceFirstChar { it.uppercase(EN) } else low
        }
    }

    /**
     * Türkçe büyük harf; özel adlar kaynaktaki yazımıyla (`Vicki'nin patronunu soy` → `VICKI'NİN PATRONUNU SOY`,
     * `VİCKİ` değil): adın gövdesi İngilizce kuralla, eki hedef dilin kuralıyla büyür.
     */
    fun upper(text: String, names: Set<String>, languageCode: String = "tr"): String {
        val loc = Locale.forLanguageTag(languageCode)
        val sorted = names.filter { it.length >= 2 }.sortedByDescending { it.length }
        return text.split(' ').joinToString(" ") { w ->
            val n = sorted.firstOrNull { w.lowercase(EN).startsWith(it) }
            if (n != null) w.take(n.length).uppercase(EN) + w.drop(n.length).uppercase(loc) else w.uppercase(loc)
        }
    }

    /** Başlığın sonundaki nokta (cümle düzeninde giden başlığa çevirmen ekleyebilir). */
    fun dropPeriod(s: String): String = s.trim().trimEnd('.')

    /** Dükkân ya da mekân adı olan başlık çevrilmez. */
    fun isPlaceName(title: String): Boolean { val l = title.lowercase(); return PLACE.any { Regex("\\b$it\\b").containsMatchIn(l) } }

    /** Başlık hedef dilin büyük harfiyle. */
    fun upper(title: String, languageCode: String): String = title.uppercase(Locale.forLanguageTag(languageCode))

    /** Bilinen yanlış çeviriler düzeltilir. */
    fun fix(text: String): String = FIXES.fold(text) { t, (a, b) -> t.replace(a, b) }
        // BuckMe birikim seviyesinin adı (`You are Bucked Dry.`): çevirmen adı yüklem yapıyordu ("Bucked Dry'sınız").
        .replace(Regex("Bucked Dry['’]s[ıi]n[ıi]z"), "Bucked Dry seviyesindesiniz")
        .replace(Regex("Bucked Dry['’]s[ıi]n\\b"), "Bucked Dry seviyesindesin")

    /**
     * Türkçenin yeri: kartın çerçevesinin hemen altı, yer yoksa üstü; o da yetmezse yazı küçülür.
     * [frameBottom]/[frameTop] çerçeve (parlaklığı 130'dan düşük kenar) biliniyorsa.
     */
    fun place(card: LiveBox, lines: Int, frameTop: Double? = null, frameBottom: Double? = null): Pair<LiveBox, Double> {
        val lineH = (card.height / maxOf(1, lines)).coerceIn(0.02, 0.05)
        val need = lineH * (lines + 1)
        val below = (frameBottom ?: card.bottom) + 0.008
        val above = (frameTop ?: card.top) - 0.008
        return when {
            below + need <= 0.98 -> LiveBox(card.left, below, card.right, below + need) to lineH
            above - need >= 0.02 -> LiveBox(card.left, above - need, card.right, above) to lineH
            else -> {
                val space = maxOf(0.98 - below, above - 0.02)
                val small = (space / (lines + 1)).coerceAtLeast(0.012)
                (if (0.98 - below >= above - 0.02) LiveBox(card.left, below, card.right, 0.98) else LiveBox(card.left, 0.02, card.right, above)) to small
            }
        }
    }

    /**
     * Kartın koyu çerçevesi (parlaklığı 130'dan düşük noktalar): yazıların kutusundan aşağı ve yukarı, satırın en az
     * %60'ı koyu kaldıkça ilerlenir. [crop] [region] bölgesinin gri kopyası; [card] kareye göre. Sonuç kareye göre
     * (üst, alt); yazının hemen altı ya da üstü koyu değilse o yan null.
     */
    fun frame(crop: LumaPlane, region: LiveRegion, card: LiveBox): Pair<Double?, Double?> {
        val b = region.fromFrame(card)
        val x0 = (b.left * crop.width).toInt().coerceIn(0, crop.width - 1); val x1 = (b.right * crop.width).toInt().coerceIn(x0, crop.width - 1)
        fun median(y: Int): Int { val v = (x0..x1 step 2).map { crop.at(it, y) }.sorted(); return v[v.size / 2] }
        // Kartın zemini düzdür: koyu kalan ve zeminin parlaklığından (başlangıç satırının ortancası) en çok 20 ayrılan
        // satırlar karttır. Kartın altındaki koyu ama farklı sahne (işaretçi görünümü) çerçeveye katılmaz.
        var ref = 0
        fun dark(y: Int): Boolean {
            var n = 0; var d = 0
            var x = x0
            while (x <= x1) { n++; val l = crop.at(x, y); if (l < FRAME_DARK && abs(l - ref) <= FRAME_SAME) d++; x += 2 }
            return n > 0 && d >= n * 0.6
        }
        fun walk(start: Int, step: Int): Int? {
            var y = start
            if (y !in 0 until crop.height) return null
            ref = median(y)
            if (!dark(y)) return null
            while (y + step in 0 until crop.height && dark(y + step)) y += step
            return y
        }
        val top = walk((b.top * crop.height).toInt() - 2, -1)?.let { region.top + it.toDouble() / crop.height * region.height }
        val bottom = walk((b.bottom * crop.height).toInt() + 2, 1)?.let { region.top + (it + 1).toDouble() / crop.height * region.height }
        return top to bottom
    }

    const val FRAME_DARK = 130
    private const val FRAME_SAME = 20

    fun item(box: LiveBox, lineHeight: Double, text: String, icons: List<com.ninotranslator.core.link.LinkIcon> = emptyList()): Map<String, Any?> =
        linkedMapOf<String, Any?>("text" to text, "box" to ScreenPlan.box(box), "line" to lineHeight, "card" to true, "paragraphs" to true).also { m ->
            val used = com.ninotranslator.core.link.IconPlaceholders.ids(text).toSet()
            com.ninotranslator.core.link.LinkIcon.encode(icons.filter { it.id in used })?.let { m["icons"] = it }
        }
}

/** Kart hafızası: en çok 200; aynı kartın yarım okuması tam okumanın yerine geçmez. */
class MapCardMemory(private val max: Int = MapCards.MEMORY) {
    /** Anahtar: kartın metni + `|` + alt satırların okunan biçimi (NinoCore `memoryKey`). */
    private val map = LinkedHashMap<String, String>()

    private fun full(c: MapCardText) = c.key + "|" + c.statsKey
    private fun text(k: String) = k.substringBefore('|')
    private fun stats(k: String) = k.substringAfter('|')

    @Synchronized fun get(c: MapCardText): String? = map[full(c)]
        ?: map.entries.firstOrNull { (k, _) -> stats(k) == c.statsKey && text(k).startsWith(c.key) && c.key.length >= 12 }?.value

    @Synchronized fun put(c: MapCardText, translation: String) {
        // Yarım okuma (daha kısa anahtar) tam okumanın üstüne yazılmaz.
        if (map.keys.any { it != full(c) && stats(it) == c.statsKey && text(it) != c.key && text(it).startsWith(c.key) }) return
        map.remove(full(c)); map[full(c)] = translation
        while (map.size > max) map.remove(map.keys.first())
    }
}

/**
 * Harita ve telefon zamanlaması (okuma.md 9–10): harita ekranı görüldükten sonra 5 sn açık sayılır (altyazı
 * okunmaz); harita açıkken ve kapandıktan sonra 8 sn telefon aranmaz; harita kartı açıkken ve kapandıktan 10 sn
 * sonrasına kadar 1.5 sn'de, yoksa 2 sn'de bir okunur.
 */
class MapState {
    private var seenAt = Long.MIN_VALUE / 2

    fun onMapSeen(nowMs: Long) { seenAt = nowMs }
    fun mapOpen(nowMs: Long) = nowMs - seenAt <= OPEN_MS
    fun phoneBlocked(nowMs: Long) = nowMs - seenAt <= OPEN_MS + PHONE_AFTER_MS
    fun cardIntervalMs(nowMs: Long) = if (nowMs - seenAt <= OPEN_MS + MapCards.MAP_FAST_AFTER_MS) MapCards.MAP_INTERVAL_MS else MapCards.NORMAL_INTERVAL_MS

    companion object {
        const val OPEN_MS = 5_000L
        const val PHONE_AFTER_MS = 8_000L
    }
}

/**
 * GTA 6'da altyazıdan atılanlar (okuma.md 9). Kutular kareye göre. Telefon açıkken ya da son 5 sn içinde
 * görüldüyse telefonun içindeki ve 0.8 çizgisinin üstündeki satırlar ve telefonda son 30 sn'de görülen mesajların
 * 3+ sözcüklü parçaları; yalnız oyun GTA 6 olarak biliniyorsa ([gta6]) her zaman sağ alt mesaj kartı, ortadan uzak
 * satırlar, açık zeminde koyu yazı ve telefon uygulaması yazıları. Birden çok iş parçacığından çağrılır.
 */
class Gta6SubtitleRules {
    private var phone: LiveBox? = null
    private var phoneAt = Long.MIN_VALUE / 2
    private val recent = ArrayDeque<Pair<String, Long>>()

    @Synchronized fun onPhone(box: LiveBox?, nowMs: Long) { if (box != null) { phone = box; phoneAt = nowMs } }

    @Synchronized fun onMessages(texts: List<String>, nowMs: Long) {
        for (t in texts) recent.addLast(LiveText.key(t) to nowMs)
        while (recent.size > 200) recent.removeFirst()
    }

    @Synchronized fun phoneActive(nowMs: Long) = phone != null && nowMs - phoneAt <= PHONE_RECENT_MS

    /**
     * Satır açık telefonun içinde mi (0.02 payla, alt kenar boyamadaki gibi uzatılmış); harita kartı telefon
     * yazısından çıkarılmaz.
     */
    @Synchronized fun insidePhone(box: LiveBox, nowMs: Long): Boolean {
        val p = blackout(nowMs) ?: return false
        return box.left >= p.left - 0.02 && box.right <= p.right + 0.02 && box.top >= p.top - 0.02 && box.bottom <= p.bottom + 0.02
    }

    /** Telefonun altyazı bölgesine giren kısmı (okumadan önce siyaha boyanır): alt kenar en çok 0.15 uzar, 0.84'ün altına inmez. */
    @Synchronized fun blackout(nowMs: Long): LiveBox? {
        val p = phone?.takeIf { phoneActive(nowMs) } ?: return null
        return p.copy(bottom = maxOf(p.bottom, minOf(p.bottom + 0.15, 0.84).coerceAtLeast(p.bottom)))
    }

    /** true: satır altyazı değil. [darkOnLight] açık zeminde koyu yazı (mesaj balonu). */
    @Synchronized fun drop(text: String, box: LiveBox?, nowMs: Long, darkOnLight: Boolean = false, gta6: Boolean = true): Boolean {
        // Bilinen uygulama satırı (tam eşleşme) oyun bilinmese ve telefon görülmese de atılır.
        if (PhoneText.isExactAppLine(text)) return true
        if (gta6 && (PhoneText.isAppText(text) || darkOnLight)) return true
        if (box != null) {
            if (gta6 && box.left >= 0.66 && box.top >= 0.74) return true
            if (gta6 && kotlin.math.abs(box.midX - 0.5) > 0.12) return true
            val p = phone
            if (p != null && phoneActive(nowMs)) {
                if (box.left >= p.left - 0.02 && box.right <= p.right + 0.02 && box.top >= p.top - 0.02 && box.bottom <= p.bottom + 0.02) return true
                if (box.top < 0.8) return true
            }
        }
        if (LiveText.tokens(text).size >= 3) {
            val k = LiveText.key(text)
            while (recent.isNotEmpty() && nowMs - recent.first().second > MESSAGE_MS) recent.removeFirst()
            if (k.isNotEmpty() && recent.any { it.first.contains(k) }) return true
        }
        return false
    }

    companion object {
        const val PHONE_RECENT_MS = 5_000L
        const val MESSAGE_MS = 30_000L
    }
}
