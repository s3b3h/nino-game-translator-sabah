// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.reading.live.GameElement
import com.ninotranslator.core.reading.live.ScreenRefresh
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** Telefon tam ekranındaki sohbet balonu. */
data class MirrorBubble(val text: String, val outgoing: Boolean)

/**
 * Telefon tam ekranında, TV'ye giden `screen` öğelerinin sade (siyah-beyaz) kutusu. Görüntü, renk ve yer taşınmaz;
 * yalnız yazı ve türü.
 */
sealed interface MirrorBox {
    /** Aynı kutunun yenilemelerde değişmeyen anahtarı (sıra ve geçiş için). */
    val key: String

    /** Oyun içi telefon sohbeti: başlıkta kişi adı, gelen/giden balonlar (eskiden yeniye). */
    data class Chat(override val key: String, val title: String, val bubbles: List<MirrorBubble>) : MirrorBox

    /** Harita görev kartı: başlık (yoksa null) ve açıklama paragrafları. */
    data class Card(override val key: String, val title: String?, val body: List<String>) : MirrorBox

    /** Mesaj ya da arama kartı: tek satır (en çok 2), başta mesaj/telefon simgesi. */
    data class Notice(override val key: String, val call: Boolean, val text: String) : MirrorBox

    /** Telefon uygulaması ve diğer öğeler: satır satır. */
    data class Lines(override val key: String, val lines: List<String>) : MirrorBox
}

/** Altyazının üstündeki ince satır (görev şeridi, köşe, seçim satırı; ek alan, TV'de `region`). */
data class MirrorStrip(val id: String, val text: String)

data class MirrorState(
    /** Gösterilecek kutular: en yenisi başta, en çok [ScreenMirrorBook.MAX_BOXES]. */
    val boxes: List<MirrorBox> = emptyList(),
    /** İnce satırlar: önce görev şeridi, köşe ve seçim satırları, sonra ek alanlar (eklenme sırasıyla). */
    val strips: List<MirrorStrip> = emptyList(),
    /** Kutuların süresi (TV'deki `durationMs` gibi; 60 sn'de bir yenilenir). Saat [ScreenMirror.nowMs] ile aynı. */
    val boxesUntilMs: Long = 0,
)

/** TV `screen` öğelerinden kutu modeli (saf). */
object MirrorBoxes {
    const val CHAT = "chat:"
    const val CARD = "card"
    const val LINES = "lines"
    const val MESSAGE = "message"
    const val CALL = "call"
    private val STRIP_ORDER = listOf(GameElement.QUEST_STRIP, GameElement.CORNER, GameElement.HINT)

    /**
     * Görev şeridi, köşe ve seçim satırları: kutu değil, altyazının üstünde ince satır (önce şerit, sonra köşe, seçim).
     * Seçim menüsünün satırları tek satırda " · " ile birleşir (en çok 2 ince satır gösterilir).
     */
    fun strips(items: List<Map<String, Any?>>): List<MirrorStrip> = STRIP_ORDER.mapNotNull { kind ->
        val texts = items.filter { it[GameElement.KIND] == kind }
            .map { KeyGlyphs.resolveIcons(it["text"] as? String ?: "", it["icons"]).replace('\n', ' ').trim() }
            .filter { it.isNotEmpty() }
        if (texts.isEmpty()) null else MirrorStrip("screen:$kind", texts.joinToString(" · "))
    }

    /**
     * Öğeler TV listesinin sırasıyla okunur: `backdrop` + `plain` başlık + `side` balonlar telefon sohbetidir; `card`
     * harita kartıdır (ilk satır başlık); geri kalanlar tek "satırlar" kutusunda toplanır.
     */
    fun fromItems(items: List<Map<String, Any?>>): List<MirrorBox> {
        val out = ArrayList<MirrorBox>()
        var chat: ChatBuilder? = null
        val lines = ArrayList<String>()
        fun closeChat() {
            chat?.build()?.let { out += it }
            chat = null
        }
        for (item in items) {
            val text = KeyGlyphs.resolveIcons(item["text"] as? String ?: "", item["icons"]).trim()
            val kind = item[GameElement.KIND]
            if (kind in STRIP_ORDER) continue
            when {
                kind == GameElement.MESSAGE_CARD || kind == GameElement.CALL_CARD -> {
                    closeChat()
                    val call = kind == GameElement.CALL_CARD
                    if (text.isNotEmpty()) out += MirrorBox.Notice(if (call) CALL else MESSAGE, call, text.split('\n').map { it.trim() }.filter { it.isNotEmpty() }.joinToString(" · "))
                }
                item["backdrop"] == true -> { closeChat(); chat = ChatBuilder(boxOf(item)) }
                chat != null && item["plain"] == true -> { if (text.isNotEmpty()) chat!!.title = text }
                chat != null && item["side"] == true -> { if (text.isNotEmpty()) chat!!.bubble(text, boxOf(item)) }
                else -> {
                    closeChat()
                    if (text.isEmpty()) continue
                    if (item["card"] == true) out += card(text) else lines += text
                }
            }
        }
        closeChat()
        if (lines.isNotEmpty()) out += MirrorBox.Lines(LINES, lines)
        return out
    }

    private fun card(text: String): MirrorBox.Card {
        val parts = text.split('\n').map { it.trim() }.filter { it.isNotEmpty() }
        return if (parts.size >= 2) MirrorBox.Card(CARD, parts.first(), parts.drop(1)) else MirrorBox.Card(CARD, null, parts)
    }

    private class Box(val left: Double, val top: Double, val right: Double)

    private fun boxOf(item: Map<String, Any?>): Box? {
        val b = item["box"] as? Map<*, *> ?: return null
        val l = (b["left"] as? Number)?.toDouble() ?: return null
        val r = (b["right"] as? Number)?.toDouble() ?: return null
        return Box(l, (b["top"] as? Number)?.toDouble() ?: 0.0, r)
    }

    private class ChatBuilder(private val panel: Box?) {
        var title = ""
        private val bubbles = ArrayList<Pair<Double, MirrorBubble>>()

        /**
         * Giden balon (PhoneLayout.chat sağa yaslar): ortası sütunun sağ yarısında. iOS'taki "sol kenar %20'den sağda"
         * şartı burada yok: Android'in tam genişlik giden balonu sütunun %11'inden başlar. Sütun yoksa gelen.
         */
        fun bubble(text: String, b: Box?) {
            val out = if (panel != null && b != null) {
                val w = panel.right - panel.left
                (b.left + b.right) / 2 > panel.left + w / 2
            } else false
            bubbles += (b?.top ?: bubbles.size.toDouble()) to MirrorBubble(text, out)
        }

        fun build(): MirrorBox.Chat? = if (bubbles.isEmpty() && title.isEmpty()) null
            else MirrorBox.Chat(CHAT + title, title, bubbles.sortedBy { it.first }.map { it.second })
    }
}

/** Konuşan adı (iOS ile aynı): ":"den önce 2–24 karakter, en az 2 harf, küçük harf yok ("KIRK:", "JASON & LUCIA:"). */
object SpeakerName {
    /** Adın ":" dahil uzunluğu; ad yoksa 0. */
    fun length(text: String): Int {
        val i = text.indexOf(':')
        if (i < 2 || i > 24) return 0
        val name = text.substring(0, i)
        if ('\n' in name || name.count { it.isLetter() } < 2 || name.any { it.isLowerCase() }) return 0
        return i + 1
    }
}

/** Tuş simgeleri: metinde satır içinde küçük çerçeveli işaret olarak gösterilir. */
object KeyGlyphs {
    enum class Kind { TEXT, KEY, HIGHLIGHT }

    /** Yön tuşunun (d-pad) işareti; telefon ekranı bunu çizilmiş d-pad simgesiyle gösterir. */
    const val DPAD = "✜"

    /** Metin parçası: düz yazı, tuş işareti ya da `⟦sözcük⟧` vurgusu. */
    data class Part(val text: String, val kind: Kind = Kind.TEXT) {
        val key: Boolean get() = kind == Kind.KEY
    }

    private val NAMES = mapOf(
        "cross" to "✕", "circle" to "○", "square" to "□", "triangle" to "△",
        "dpad-up" to "↑", "dpad-down" to "↓", "dpad-left" to "←", "dpad-right" to "→", "dpad" to "✜",
        "options" to "OPTIONS", "create" to "CREATE", "touchpad" to "TOUCHPAD",
    )
    private val PLACEHOLDER = Regex("⟦(T\\d{1,2})⟧")
    private const val GLYPHS = "△○◯✕✖×□▢■↑↓←→✜"
    private val TOKEN = Regex("\\[([$GLYPHS]|[LR][123]|OPTIONS|CREATE|TOUCHPAD)]|(?<![\\p{L}\\p{N}])([LR][123])(?![\\p{L}\\p{N}])|([△○◯✕✖□▢])|⟦([^⟦⟧]+)⟧")

    /** `⟦T1⟧` yer tutucuları öğenin `icons` listesindeki adla işarete döner; simgesi olmayan yer tutucu atılır. */
    fun resolveIcons(text: String, icons: Any?): String {
        if ('⟦' !in text) return text
        val byId = (icons as? List<*>).orEmpty().mapNotNull { it as? Map<*, *> }.associate { m ->
            val name = (m["name"] as? String)?.lowercase()
            val glyph = when {
                name != null -> NAMES[name] ?: name.uppercase().takeIf { it.matches(Regex("[LR][123]")) }
                m["png"] != null -> "■"
                else -> null
            }
            (m["id"] as? String) to glyph
        }
        return PLACEHOLDER.replace(text) { r -> byId[r.groupValues[1]]?.let { "[$it]" } ?: "" }.replace(Regex(" {2,}"), " ")
    }

    /** Metni düz yazı ve tuş işaretlerine ayırır (`[✕]`, `[L2]`, tek başına `R1`, `△`). */
    fun split(text: String): List<Part> {
        val out = ArrayList<Part>()
        var last = 0
        for (m in TOKEN.findAll(text)) {
            if (m.range.first > last) out += Part(text.substring(last, m.range.first))
            val hl = m.groupValues[4]
            if (hl.isNotEmpty()) out += Part(hl, Kind.HIGHLIGHT) else {
                val key = m.groupValues.drop(1).first { it.isNotEmpty() }
                out += Part(if (key == "◯") "○" else if (key == "✖" || key == "×") "✕" else if (key == "▢") "□" else key, Kind.KEY)
            }
            last = m.range.last + 1
        }
        if (last < text.length) out += Part(text.substring(last))
        return out
    }
}

/**
 * Kutuların ve ek alan satırlarının defteri. Her kutu anahtarıyla ilk görüldüğü anı taşır: aynı listenin 60 sn'lik
 * yeniden gönderimi sırayı ve geçişi değiştirmez; yeni tür gelince en yeni başa geçer. Saat dışarıdan (ms).
 */
class ScreenMirrorBook(private val clock: () -> Long) {
    private val _state = MutableStateFlow(MirrorState())
    val state: StateFlow<MirrorState> = _state.asStateFlow()
    private val firstSeen = HashMap<String, Long>()
    private var order = 0L
    private val strips = LinkedHashMap<String, String>()
    private var screenStrips: List<MirrorStrip> = emptyList()

    /** TV'ye `screen` gitti (katman). */
    @Synchronized fun screen(items: List<Map<String, Any?>>, durationMs: Int = ScreenRefresh.DURATION_MS) {
        val boxes = MirrorBoxes.fromItems(items)
        val keys = boxes.map { it.key }.toSet()
        firstSeen.keys.retainAll(keys)
        // Aynı listede birlikte gelenler: listede sonra gelen daha yeni sayılır.
        boxes.forEach { b -> if (b.key !in firstSeen) firstSeen[b.key] = ++order }
        val sorted = boxes.sortedByDescending { firstSeen[it.key] }.take(MAX_BOXES)
        screenStrips = MirrorBoxes.strips(items)
        _state.value = _state.value.copy(boxes = sorted, boxesUntilMs = clock() + durationMs, strips = allStrips())
    }

    /** TV'ye `screen-clear` gitti ya da liste "Ekranı çevir" sonuçlarıyla değişti. */
    @Synchronized fun screenClear() {
        firstSeen.clear()
        screenStrips = emptyList()
        if (_state.value.boxes.isNotEmpty()) _state.value = _state.value.copy(boxes = emptyList(), boxesUntilMs = 0)
        publishStrips()
    }

    /** TV'ye `region` gitti; [text] boşsa satır kalkar. */
    @Synchronized fun region(id: String, text: String) {
        if (text.isBlank()) strips.remove(id) else strips[id] = text.trim()
        publishStrips()
    }

    /** TV'ye `region-clear` gitti. */
    @Synchronized fun regionClearAll() { strips.clear(); publishStrips() }

    @Synchronized fun reset() { firstSeen.clear(); strips.clear(); screenStrips = emptyList(); _state.value = MirrorState() }

    /** Kutular süresi dolmadan görünür mü (yenileme gelmediyse TV'deki gibi kalkar). */
    fun boxesVisible(s: MirrorState, nowMs: Long): Boolean = s.boxes.isNotEmpty() && nowMs < s.boxesUntilMs

    private fun allStrips(): List<MirrorStrip> = screenStrips + strips.map { (id, t) -> MirrorStrip(id, t) }

    private fun publishStrips() {
        val list = allStrips()
        if (list != _state.value.strips) _state.value = _state.value.copy(strips = list)
    }

    companion object {
        const val MAX_BOXES = 2
    }
}

/** Uygulamanın tek defteri: hizmet (ScreenChannel, ExtraAreaReader) yazar, telefon tam ekranı okur. */
object ScreenMirror {
    fun nowMs(): Long = System.nanoTime() / 1_000_000
    val book = ScreenMirrorBook(::nowMs)
    val state: StateFlow<MirrorState> get() = book.state
}

/**
 * Telefon yatay düzeninde hangi kutunun büyük kutuda, hangisinin üstte küçük sekmede durduğu (iOS ile ortak; saf).
 * Kutular en yenisi başta gelir. Kullanıcı sekmeye dokunursa o kutu büyür; yeni bir kutu gelince seçim düşer ve en
 * yenisi büyük kutuya geçer.
 */
object MirrorFocus {
    /** Kullanıcının seçimi: seçilen kutunun anahtarı ve o an en yeni olan kutunun anahtarı. */
    data class Choice(val key: String, val newestAtChoice: String)
    data class Pick(val main: MirrorBox?, val tab: MirrorBox?)

    fun pick(boxes: List<MirrorBox>, choice: Choice?): Pick {
        if (boxes.isEmpty()) return Pick(null, null)
        val newest = boxes.first()
        val chosen = choice?.takeIf { it.newestAtChoice == newest.key }?.let { c -> boxes.firstOrNull { it.key == c.key } }
        val main = chosen ?: newest
        return Pick(main, boxes.firstOrNull { it.key != main.key })
    }

    /** Sekmeye dokunuldu: yer değiştirir. */
    fun swap(boxes: List<MirrorBox>, choice: Choice?): Choice? {
        val p = pick(boxes, choice)
        val tab = p.tab ?: return choice
        return Choice(tab.key, boxes.first().key)
    }
}

/** Kullanıcı kutuyu kaydırdıysa [delayMs] sonra en yeniye (sohbette en alta) dönülür; saat dışarıdan (ms). */
class ScrollReturn(private val delayMs: Long = DELAY_MS) {
    private var touchedAt: Long? = null

    /** Kullanıcı parmakla kaydırdı (ya da hâlâ kaydırıyor). */
    fun userScrolled(nowMs: Long) { touchedAt = nowMs }

    /** Kendiliğinden en yeniye inilebilir mi (kullanıcı hiç dokunmadı ya da süre doldu). */
    fun mayFollow(nowMs: Long): Boolean = touchedAt.let { it == null || nowMs - it >= delayMs }

    /** Dönüşe kalan süre (ms); bekleme yoksa 0. */
    fun remainingMs(nowMs: Long): Long = touchedAt?.let { maxOf(0, delayMs - (nowMs - it)) } ?: 0

    fun returned() { touchedAt = null }

    companion object { const val DELAY_MS = 5_000L }
}
