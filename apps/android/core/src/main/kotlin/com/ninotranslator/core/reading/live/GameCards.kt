// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

/**
 * Sağ alttaki mesaj ve arama kartı (NinoCore `GameReading.Cards`, okuma-hatti §14). Kutular kareye göre (0–1).
 * Kişi mesajı (`Donnie` / gövde), uygulama bildirimi (`BuckMe` / gövde; ad çevrilmez) ve arama (`Harbor Cabs` /
 * `Calling...`, `Kirk` / `00:05`, tek satır `Kirk 00:05`).
 */
object GameCards {
    /** Kartın arandığı köşe (NinoCore "mesaj köşesi"). */
    const val CORNER_LEFT = 0.66
    const val CORNER_TOP = 0.74

    data class Card(val name: String, val body: String, val box: LiveBox?, val firstBodyHeight: Double?)

    enum class CallState(val turkish: String, val english: String) {
        CALLING("aranıyor…", "Calling…"),
        INCOMING("seni arıyor…", "Incoming call"),
        ENDED("arama bitti", "Call ended"),
        /** Konuşma sürüyor (sayaç): gösterilmez. */
        TALKING("", ""),
    }

    data class Call(val name: String, val state: CallState, val box: LiveBox?, val firstLineHeight: Double?)

    private const val NAME_BANNED = ".,!?:;…\""
    private val CLOCK = Regex("^\\d{1,2}:\\d{2}$")
    private val ONE_LINE_CALL = Regex("^(.{2,30}?)\\s+(\\d{1,2}:\\d{2})$")
    private val STATUS = mapOf(
        "calling" to CallState.CALLING, "dialing" to CallState.CALLING, "dialling" to CallState.CALLING,
        "connecting" to CallState.CALLING, "ringing" to CallState.CALLING,
        "incoming call" to CallState.INCOMING, "incoming" to CallState.INCOMING,
        "call ended" to CallState.ENDED, "ended" to CallState.ENDED, "call failed" to CallState.ENDED, "busy" to CallState.ENDED,
        "no answer" to CallState.ENDED, "unavailable" to CallState.ENDED,
    )

    /** Gönderen adı mı? 1–4 sözcük, her biri büyük harfle (ya da `&`) başlar ve en çok bir büyük harf taşır. */
    fun isName(s: String): Boolean {
        val t = s.trim()
        val w = GameWords.words(t)
        if (t.length !in 2..30 || w.size !in 1..4) return false
        if (!w.all { (it.first().isUpperCase() || it.first() == '&') && it.count { c -> c.isUpperCase() } <= 1 }) return false
        return GameWords.hasLower(t) && t.none { it in NAME_BANNED }
    }

    /** Uygulama bildirimi adı (`BuckMe`): tek sözcük, harf, büyük harfle başlar, içinde en çok 2 büyük harf daha. */
    fun isAppName(s: String): Boolean {
        val t = s.trim()
        if (t.length !in 4..16 || !t.all { it.isLetter() } || !t.first().isUpperCase()) return false
        val rest = t.drop(1)
        if (rest.none { it.isUpperCase() } || t.none { it.isLowerCase() }) return false
        return rest.count { it.isUpperCase() } <= 2
    }

    /** İlk satırdan harfsiz parçalar (okundu tikleri) ve sondaki alıcı satırı atılır. */
    fun tidy(lines: List<LiveLine>): List<LiveLine> {
        val ls = lines.toMutableList()
        if (ls.isNotEmpty()) ls[0] = ls[0].copy(text = GameWords.words(ls[0].text).dropWhile { w -> w.none { it.isLetter() } }.joinToString(" "))
        if (ls.size >= 3) {
            val last = ls.last()
            val w = GameWords.words(last.text).filter { t -> t.any { it.isLetter() } }
            val arrow = "→" in last.text || "->" in last.text
            if (w.size in 1..3 && w.all { it.first().isUpperCase() } && (arrow || GameWords.words(last.text).size == 1)) ls.removeAt(ls.lastIndex)
        }
        return ls
    }

    fun isList(lines: List<LiveLine>): Boolean {
        if (lines.size < 3) return false
        val names = lines.count { isName(it.text) }
        val dots = lines.count { it.text.endsWith("...") || it.text.endsWith("…") }
        return names >= 2 || dots >= 2
    }

    /** Sağ alt köşedeki satırlar (yukarıdan aşağı). Harfsiz satırlar atılır; saat satırı kalır (arama sayacı). */
    fun cornerLines(lines: List<LiveLine>): List<LiveLine> = lines
        .filter { l -> l.box != null && l.box.left >= CORNER_LEFT && l.box.top >= CORNER_TOP }
        .filter { GameWords.letters(it.text) >= 2 || TickingClock.isClockLine(it.text) }
        .sortedWith(compareBy({ it.box!!.top }, { it.box!!.left }))

    /** Mesaj kartı; kart değilse null. */
    fun card(raw: List<LiveLine>): Card? {
        val lines = tidy(raw.filter { GameWords.letters(it.text) >= 2 })
        if (isList(lines) || lines.size < 2 || !(isName(lines[0].text) || isAppName(lines[0].text))) return null
        val body = lines.drop(1).joinToString(" ") { it.text }
        val nb = lines[0].box; val bb = lines[1].box
        if (nb != null && bb != null && nb.bottom > bb.top + 0.01) return null
        if (GameWords.words(body).size >= 3) {
            if (!GameWords.hasLower(body)) return null
        } else if (body.none { it.isLetter() } || nb == null || bb == null || nb.left < 0.55 || bb.left < 0.55) return null
        val box = lines.mapNotNull { it.box }.takeIf { it.isNotEmpty() }?.reduce(LiveBox::union)
        return Card(lines[0].text, body, box, bb?.height)
    }

    /** Arama kartı; değilse null. Tek satır `Kirk 00:05` da konuşma sayılır (sayaç ayrı satır okunmayabilir). */
    fun call(raw: List<LiveLine>): Call? {
        val lines = tidy(raw)
        val box = lines.mapNotNull { it.box }.takeIf { it.isNotEmpty() }?.reduce(LiveBox::union)
        if (lines.size == 1) {
            val m = ONE_LINE_CALL.matchEntire(lines[0].text.trim()) ?: return null
            val name = m.groupValues[1].trim()
            return if (isName(name)) Call(name, CallState.TALKING, box, lines[0].box?.height) else null
        }
        if (lines.size != 2 || !isName(lines[0].text)) return null
        val second = lines[1].text.trim().trimEnd('.', '…', ' ')
        val state = STATUS[second.lowercase()] ?: if (CLOCK.matches(second)) CallState.TALKING else return null
        return Call(lines[0].text.trim(), state, box, lines[0].box?.height)
    }

    /** Kartın üstündeki açık buzlu kart (§14.2): "Ad: çeviri". */
    fun layout(card: Card, translation: String): GameElement? {
        val b = card.box ?: return null
        val lh = minOf(card.firstBodyHeight ?: 0.03, 0.032) * 0.85
        val text = "${card.name}: $translation"
        val left = b.left - 0.012
        val right = minOf(0.995, maxOf(b.right + 0.012, left + 0.18))
        val rows = GameWords.lineCount(text, right - left, lh)
        val height = lh * rows * 1.25 + 0.02
        val top = maxOf(0.0, b.top - 0.018 - height - 0.012)
        return GameElement.lightFrost(GameElement.MESSAGE_CARD, "card", LiveBox(left, top, right, top + height), text, lh)
    }

    /** Arama yazısı ("Kirk aranıyor…"): kartın üstünde, eğik. Konuşma sürüyorsa ([status] boş) yok. */
    fun layout(call: Call, status: String): GameElement? {
        val b = call.box ?: return null
        if (status.isBlank()) return null
        val lh = minOf(call.firstLineHeight ?: 0.03, 0.032) * 0.8
        val height = lh * 1.3
        val top = b.top - height - 0.035
        val right = maxOf(b.right, b.left + 0.2)
        return GameElement(GameElement.CALL_CARD, "call", LiveBox(b.left, top, right, top + height), "${call.name} $status", lh, italic = true)
    }
}

/**
 * Mesaj kartının gösterimi (NinoCore `CardPresenter`; kalkma kuralı Android'in ortak histerezisinde,
 * [ScreenItemBoard]). Kart iki okuma aynıysa çevrilir; çevirisi bilinen kart her kararlı okumada yeniden gösterilir
 * (Ekranı çevir sonrası geri gelir). Telefon açıkken ya da kart sağ altta değilse hemen kalkar.
 */
class MessageCardWatcher(private val memorySize: Int = 40) {
    sealed interface Step {
        /** Kart görüldü, henüz çevrilmedi (eski öğe durur). */
        data object Wait : Step
        /** Bu okumada kart yok (histerezis). */
        data object Missing : Step
        /** Hemen kalksın. */
        data object Drop : Step
        /** Çevrilsin: [text] simgesiz gövde; sonuç [translated]'a [key] ile. */
        data class Translate(val key: String, val text: String) : Step
        data class Show(val element: GameElement) : Step
    }

    private var last: String? = null
    private var translating: String? = null
    private var shown: GameElement? = null
    private val memory = LinkedHashMap<String, String>()

    @Synchronized fun observe(card: GameCards.Card?, phoneActive: Boolean): Step {
        if (card == null) return Step.Missing
        val b = card.box
        if (phoneActive || b == null || b.left < 0.55 || b.top < 0.72) { last = null; shown = null; return Step.Drop }
        val body = body(card.body)
        memory.entries.lastOrNull { GameWords.ratio(it.key, body) >= 0.85 }?.let { return show(card, it.value) }
        val stable = last == body
        last = body
        if (!stable || translating == body) return Step.Wait
        translating = body
        return Step.Translate(body, GameWords.withoutIcons(body))
    }

    /** Çeviri geldi: öğe döner (kart kutusu yoksa null). */
    @Synchronized fun translated(card: GameCards.Card, key: String, translation: String): GameElement? {
        if (translating == key) translating = null
        memory.remove(key); memory[key] = translation
        while (memory.size > memorySize) memory.remove(memory.keys.first())
        return (show(card.copy(body = key), translation) as? Step.Show)?.element
    }

    @Synchronized fun failed(key: String) { if (translating == key) translating = null }

    @Synchronized fun reset() { last = null; translating = null; shown = null }

    private fun show(card: GameCards.Card, translation: String): Step {
        val e = GameCards.layout(card, translation) ?: return Step.Wait
        val keep = if (e.near(shown)) shown!! else e
        shown = keep
        return Step.Show(keep)
    }

    /** Gövdenin başındaki tek harfli simge kırıntısı (`b Bucked You…`) atılır. */
    private fun body(raw: String): String {
        val w = GameWords.words(raw)
        return if (w.size > 1 && w[0].length == 1 && w[0] !in setOf("a", "A", "I")) w.drop(1).joinToString(" ") else GameWords.squeeze(raw)
    }
}

/**
 * Arama kartı (NinoCore `CallPresenter`): "Ad aranıyor…" gibi durum yazısı; konuşma sürerken (sayaç) öğe yoktur.
 * Öğenin kimliği ad ve durumdur, sayaç girmez: süre ilerledikçe yeni öğe ya da çeviri olmaz.
 */
class CallWatcher {
    sealed interface Step {
        data object Wait : Step
        data object Missing : Step
        data object Drop : Step
        data class Show(val element: GameElement) : Step
    }

    private var shown: GameElement? = null

    /** [status]: durumun hedef dildeki yazısı; henüz yoksa null (çeviri bekleniyor). */
    @Synchronized fun observe(call: GameCards.Call?, status: (GameCards.CallState) -> String?): Step {
        if (call == null) return Step.Missing
        if (call.state == GameCards.CallState.TALKING) { shown = null; return Step.Drop }
        val text = status(call.state) ?: return Step.Wait
        val e = GameCards.layout(call, text) ?: return Step.Wait
        val keep = if (e.near(shown)) shown!! else e
        shown = keep
        return Step.Show(keep)
    }

    @Synchronized fun reset() { shown = null }
}

/**
 * Arama kartının sayacı (`00:05`, `Kirk 00:05`) her saniye değişir: okumanın izinde bu satırlar karartılır, sayaç
 * ilerledi diye yeniden okunmaz (NinoCore `TickingClock`). Altyazıdaki saat (`Meet me at 10:30`) etkilenmez.
 */
object TickingClock {
    private val PATTERN = Regex("^(\\S+\\s+)?\\d{1,2}:\\d{2}$")

    fun isClockLine(text: String) = PATTERN.matches(text.trim())

    /** Karartılacak kutular (satırların kutularıyla aynı koordinatta; %15 / %25 paylı). */
    fun masks(lines: List<LiveLine>): List<LiveBox> = lines.mapNotNull { l ->
        val b = l.box?.takeIf { isClockLine(l.text) } ?: return@mapNotNull null
        val px = b.width * 0.15; val py = b.height * 0.25
        LiveBox(maxOf(0.0, b.left - px), maxOf(0.0, b.top - py), minOf(1.0, b.right + px), minOf(1.0, b.bottom + py))
    }

    /** [crop]'un kaba izi; [masks] (kırpmaya göre) karartılmış. */
    fun trace(crop: LumaPlane, masks: List<LiveBox>): CoarseTrace {
        if (masks.isEmpty()) return FrameTrace.coarse(crop)
        val data = ByteArray(crop.width * crop.height)
        for (y in 0 until crop.height) System.arraycopy(crop.data, y * crop.rowStride, data, y * crop.width, crop.width)
        for (m in masks) {
            val x0 = (m.left * crop.width).toInt().coerceIn(0, crop.width); val x1 = kotlin.math.ceil(m.right * crop.width).toInt().coerceIn(0, crop.width)
            val y0 = (m.top * crop.height).toInt().coerceIn(0, crop.height); val y1 = kotlin.math.ceil(m.bottom * crop.height).toInt().coerceIn(0, crop.height)
            for (y in y0 until y1) java.util.Arrays.fill(data, y * crop.width + x0, y * crop.width + x1, 0)
        }
        return FrameTrace.coarse(LumaPlane(data, crop.width, crop.height))
    }
}

/**
 * Yan okumanın kapısı: iz (sayaç karartılmış) öncekiyle aynıysa en çok [maxReuseMs] boyunca yeniden okunmaz.
 * Okuma hatasında [forget].
 */
class TraceReadGate(private val maxReuseMs: Long = MAX_REUSE_MS) {
    private var last: CoarseTrace? = null
    private var readAt = Long.MIN_VALUE / 2

    @Synchronized fun shouldRead(trace: CoarseTrace, nowMs: Long): Boolean {
        if (trace == last && nowMs - readAt < maxReuseMs) return false
        last = trace; readAt = nowMs
        return true
    }

    @Synchronized fun forget() { last = null }

    companion object {
        const val MAX_REUSE_MS = 3_000L
    }
}
