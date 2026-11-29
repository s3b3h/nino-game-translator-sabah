// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.reading.live

import java.util.concurrent.ConcurrentHashMap

/**
 * GTA 6'nın telefon ve harita dışındaki ekran öğeleri (NinoCore okuma-hatti §12–§14), ortak tahtada ([ScreenItemBoard])
 * kendi türleriyle: mesaj kartı, arama kartı, görev şeridi, sağ üst bildirim (`Map updated`), seçim menüsü. Kalkmaları
 * telefon ve harita kartıyla aynı histerezisle (3 kaçırma + 4 sn + bölgenin görüntüsel değişimi); telefon açılınca mesaj
 * kartı, konuşma başlayınca arama yazısı, menü açılınca bildirim ve seçim menüsü hemen kalkar.
 *
 * İki giriş: [band] alt şerit okuması ([BAND_REGION]; kartlar ve görev şeridi), [wide] harita okuması (bildirim ve
 * seçim menüsü). Satır kutuları kareye göre; [crop] okunan bölgenin gri kırpması (iz için). Çeviriler [translate] ile
 * beklenerek yapılır (bir öğenin çevirisi bitmeden o okuma bitmez). Dönen true: TV listesi değişti.
 */
class GameNotices(
    private val board: ScreenItemBoard,
    private val translate: suspend (List<String>) -> List<String?>,
    /** Hedef Türkçe: arama durumu sabit Türkçe; başka dilde İngilizcesi bir kez çevrilir. */
    private val turkish: Boolean,
    isTarget: (String) -> Boolean = { false },
    /** Hedef dilin kodu (kaybolan tuş yer tutucusunun yeri için). */
    private val language: String = if (turkish) "tr" else "en",
) {
    private val messages = MessageCardWatcher()
    private val calls = CallWatcher()
    private val quest = StripWatcher(stable = true, isTarget = isTarget)
    /** Sağ üst bildirim seyrek okunur (harita okuması): ilk görülüşte çevrilir. */
    private val notice = StripWatcher(stable = false, isTarget = isTarget)
    private val choices = ChoiceWatcher()
    /** Sol üst ipucu kutusu (harita okumasından, iki okumada kararlı). */
    private val topLeft = StripWatcher(stable = true, isTarget = isTarget)
    private val placed = ConcurrentHashMap<ScreenItemBoard.Kind, List<GameElement>>()
    private val callTexts = ConcurrentHashMap<GameCards.CallState, String>()
    private val accentTerms = ConcurrentHashMap<String, String>()

    /** Son alt şerit okumasındaki sayaç satırları (kırpmaya göre): iz alınırken karartılır. */
    @Volatile var clockMasks: List<LiveBox> = emptyList(); private set
    /** Konuşma süren arama kartının sayacı (kareye göre) ve görüldüğü an. */
    @Volatile var timer: Pair<LiveBox, Long>? = null; private set

    /** Sayaç kutusu [withinMs] içinde görüldüyse (ana okuma karartsın). */
    fun timerBox(nowMs: Long, withinMs: Long = TIMER_MS): LiveBox? = timer?.takeIf { nowMs - it.second <= withinMs }?.first

    /**
     * Alt şerit okuması: sağ alttaki mesaj/arama kartı ve görev şeridi. [questLine] null ise şerit aranmaz; [color]
     * görev şeridinin renkli kopyası (vurgu için; yoksa vurgu yok). [phone] açık telefonun kutusu: içindeki yazı
     * (balonlar, telefonun arama ekranı) kart ya da şerit sayılmaz.
     */
    suspend fun band(
        all: List<LiveLine>, crop: LumaPlane, region: LiveRegion, nowMs: Long,
        questLine: Double? = null, subtitle: String? = null, subtitleBox: LiveBox? = null, phoneActive: Boolean = false,
        color: Pair<LiveRegion, RgbImage>? = null, phone: LiveBox? = null,
    ): Boolean {
        clockMasks = TickingClock.masks(all.map { l -> l.copy(box = l.box?.let(region::fromFrame)) })
        val lines = if (phone == null) all else all.filterNot { l -> l.box?.let { insideBox(it, phone) } == true }
        val corner = GameCards.cornerLines(lines)
        val call = GameCards.call(corner)
        val card = if (call == null) GameCards.card(corner) else null
        noteTimer(call, corner, nowMs)
        var changed = callStep(call, crop, region, nowMs)
        changed = cardStep(card, crop, region, phoneActive, nowMs) || changed
        val ql = if (questLine == null) emptyList() else QuestStrip.lines(lines, questLine, subtitle, subtitleBox)
        changed = questStep(ql, crop, region, color, nowMs) || changed
        return changed
    }

    /** Menü ekranı en son ne zaman görüldü ve o günden beri kaç okumada görülmedi (NinoCore menü bayrağı). */
    @Volatile private var menuSeenAt = Long.MIN_VALUE / 2
    @Volatile private var menuMisses = 0

    /**
     * Menü ekranı açık mı (NinoCore `Corners.isMenuScreen` + bayrak, okuma-hatti §12.2): duraklatma menüsünün sütunu
     * (`Map / Game / Store / Help`) bu okumada görüldüyse; görüldükten sonra 5 sn, ikinci ıskaya dek açık sayılır.
     */
    fun menuScreen(lines: List<LiveLine>, nowMs: Long): Boolean {
        if (TopLeftHint.isMenuScreen(lines.map { it.text })) { menuSeenAt = nowMs; menuMisses = 0; return true }
        if (nowMs - menuSeenAt > MENU_OPEN_MS) return false
        menuMisses++
        if (menuMisses >= 2) { menuSeenAt = Long.MIN_VALUE / 2; menuMisses = 0; return false }
        return true
    }

    /**
     * Harita okuması: sağ üst bildirim, sol üst kutu ve seçim menüsü. Menü/harita açıkken hepsi hemen kalkar; menü
     * ekranında (duraklatma menüsü: `Retry Checkpoint / Restart Mission`) köşeler hiç okunmaz.
     */
    suspend fun wide(lines: List<LiveLine>, crop: LumaPlane, region: LiveRegion, nowMs: Long, menuOpen: Boolean = false): Boolean {
        val menu = menuScreen(lines, nowMs)
        if (menuOpen || menu) return drop(ScreenItemBoard.Kind.CORNER) or drop(ScreenItemBoard.Kind.CHOICE) or drop(ScreenItemBoard.Kind.TOP_LEFT)
        var changed = noticeStep(lines, crop, region, nowMs)
        changed = topLeftStep(lines, crop, region, nowMs) || changed
        return choiceStep(lines, crop, region, nowMs) || changed
    }

    /** Ekranı çevir ya da oturum sonu: öğeler kalkar, çeviri hafızası kalır. */
    fun reset() {
        placed.clear(); timer = null; clockMasks = emptyList()
        messages.reset(); calls.reset(); quest.reset(); notice.reset(); choices.reset(); topLeft.reset()
    }

    // ---- kartlar ----

    private fun noteTimer(call: GameCards.Call?, corner: List<LiveLine>, nowMs: Long) {
        if (call?.state != GameCards.CallState.TALKING) return
        val b = TickingClock.masks(corner).reduceOrNull(LiveBox::union) ?: return
        val old = timer?.first
        timer = (if (old != null && old.containsPoint(b.midX, b.midY)) old else b) to nowMs
    }

    private suspend fun callStep(call: GameCards.Call?, crop: LumaPlane, region: LiveRegion, nowMs: Long): Boolean {
        if (call != null && call.state != GameCards.CallState.TALKING && !turkish && callTexts[call.state] == null) {
            translate(listOf(call.state.english)).firstOrNull()?.takeIf { it.isNotBlank() }?.let { callTexts[call.state] = it }
        }
        return when (val s = calls.observe(call) { st -> if (turkish) st.turkish else callTexts[st] }) {
            CallWatcher.Step.Missing -> missing(ScreenItemBoard.Kind.CALL, crop, region, nowMs)
            CallWatcher.Step.Drop -> drop(ScreenItemBoard.Kind.CALL)
            CallWatcher.Step.Wait -> { keep(ScreenItemBoard.Kind.CALL, call?.box, crop, region); false }
            is CallWatcher.Step.Show -> place(ScreenItemBoard.Kind.CALL, call!!.box!!, crop, region, listOf(s.element))
        }
    }

    private suspend fun cardStep(card: GameCards.Card?, crop: LumaPlane, region: LiveRegion, phoneActive: Boolean, nowMs: Long): Boolean =
        when (val s = messages.observe(card, phoneActive)) {
            MessageCardWatcher.Step.Missing -> missing(ScreenItemBoard.Kind.MESSAGE, crop, region, nowMs)
            MessageCardWatcher.Step.Drop -> drop(ScreenItemBoard.Kind.MESSAGE)
            MessageCardWatcher.Step.Wait -> { keep(ScreenItemBoard.Kind.MESSAGE, card?.box, crop, region); false }
            is MessageCardWatcher.Step.Show -> place(ScreenItemBoard.Kind.MESSAGE, card!!.box!!, crop, region, listOf(s.element))
            is MessageCardWatcher.Step.Translate -> {
                val out = translate(listOf(s.text)).firstOrNull()?.takeIf { it.isNotBlank() }
                val e = if (out == null) { messages.failed(s.key); null } else messages.translated(card!!, s.key, out)
                if (e == null) { keep(ScreenItemBoard.Kind.MESSAGE, card?.box, crop, region); false }
                else place(ScreenItemBoard.Kind.MESSAGE, card!!.box!!, crop, region, listOf(e))
            }
        }

    // ---- görev şeridi ----

    private suspend fun questStep(lines: List<LiveLine>, crop: LumaPlane, region: LiveRegion, color: Pair<LiveRegion, RgbImage>?, nowMs: Long): Boolean {
        val area = lines.mapNotNull { it.box }.reduceOrNull(LiveBox::union)
        // Kararlılık ham metinle; tuş simgesi yalnız çevirmeden/göstermeden önce aranır (renkli kopya, yoksa gri kırpma).
        fun prep() = ButtonIcons.prepare(lines, color?.let { IconPixels.of(it.second, it.first) } ?: IconPixels.of(crop, region))
        return when (val s = quest.observe(lines.joinToString("\n") { it.text }.ifEmpty { null }, nowMs)) {
            StripWatcher.Step.Missing -> missing(ScreenItemBoard.Kind.QUEST, crop, region, nowMs)
            StripWatcher.Step.Wait -> { keep(ScreenItemBoard.Kind.QUEST, area, crop, region); false }
            is StripWatcher.Step.Show -> { val p = prep(); showQuest(lines, withIcons(s.translation, p), p, color, crop, region) }
            is StripWatcher.Step.Translate -> {
                val p = prep()
                val out = translate(listOf(if (p.icons.isEmpty()) s.text else p.text)).firstOrNull()?.takeIf { it.isNotBlank() }
                if (out == null) { quest.failed(s.text); keep(ScreenItemBoard.Kind.QUEST, area, crop, region); false }
                else { val t = withIcons(out, p); quest.translated(s.text, t); showQuest(lines, t, p, color, crop, region) }
            }
        }
    }

    /** Çeviride kaybolan `⟦T1⟧` yer tutucusu yerine konur (Türkçede `tuşu`nun yerine ya da ilk fiilin önüne). */
    private fun withIcons(translation: String, p: ButtonIcons.Prepared) =
        if (p.icons.isEmpty()) translation else com.ninotranslator.core.link.IconPlaceholders.ensure(translation, p.ids, language)

    /** Vurgulu (pembe) ifadenin çevirideki karşılığı `⟦…⟧` ile işaretlenir; ifadenin kendi çevirisi bir kez sorulur. */
    private suspend fun showQuest(lines: List<LiveLine>, translation: String, p: ButtonIcons.Prepared, color: Pair<LiveRegion, RgbImage>?, crop: LumaPlane, region: LiveRegion): Boolean {
        var text = translation
        if (color != null) for (ph in lines.flatMap { Accent.phrases(it, color.second, color.first) }.distinct()) {
            val term = accentTerms[ph] ?: translate(listOf(ph)).firstOrNull()?.takeIf { it.isNotBlank() }?.also { accentTerms[ph] = it } ?: continue
            Accent.mark(text, term)?.let { text = it }
        }
        val e = QuestStrip.element(lines, text, p.icons) ?: return false
        return place(ScreenItemBoard.Kind.QUEST, e.box, crop, region, listOf(e))
    }

    // ---- bildirim ve seçim menüsü ----

    private suspend fun noticeStep(lines: List<LiveLine>, crop: LumaPlane, region: LiveRegion, nowMs: Long): Boolean {
        val n = TopRightNotice.find(lines)
        return when (val s = notice.observe(n?.text, nowMs)) {
            StripWatcher.Step.Missing -> missing(ScreenItemBoard.Kind.CORNER, crop, region, nowMs)
            StripWatcher.Step.Wait -> { keep(ScreenItemBoard.Kind.CORNER, n?.box, crop, region); false }
            is StripWatcher.Step.Show -> place(ScreenItemBoard.Kind.CORNER, n!!.box!!, crop, region, listOf(TopRightNotice.element(n.box, s.translation)))
            is StripWatcher.Step.Translate -> {
                val out = translate(listOf(s.text)).firstOrNull()?.takeIf { it.isNotBlank() }
                if (out == null) { notice.failed(s.text); keep(ScreenItemBoard.Kind.CORNER, n?.box, crop, region); false }
                else { notice.translated(s.text, out); place(ScreenItemBoard.Kind.CORNER, n!!.box!!, crop, region, listOf(TopRightNotice.element(n.box, out))) }
            }
        }
    }

    private suspend fun topLeftStep(all: List<LiveLine>, crop: LumaPlane, region: LiveRegion, nowMs: Long): Boolean {
        // Menü sütunu ve seçim menüsü satırları sol üst kutu sayılmaz.
        val lines = TopLeftHint.lines(all).takeIf { ls -> ls.isEmpty() || TopLeftHint.translatable(ls.joinToString(" ") { it.text }) }.orEmpty()
        val area = lines.mapNotNull { it.box }.reduceOrNull(LiveBox::union)
        fun prep() = ButtonIcons.prepare(lines, IconPixels.of(crop, region))
        return when (val s = topLeft.observe(lines.joinToString("\n") { it.text }.ifEmpty { null }, nowMs)) {
            StripWatcher.Step.Missing -> missing(ScreenItemBoard.Kind.TOP_LEFT, crop, region, nowMs)
            StripWatcher.Step.Wait -> { keep(ScreenItemBoard.Kind.TOP_LEFT, area, crop, region); false }
            is StripWatcher.Step.Show -> {
                val p = prep()
                val e = TopLeftHint.element(lines, withIcons(s.translation, p), p.icons) ?: return false
                place(ScreenItemBoard.Kind.TOP_LEFT, area!!, crop, region, listOf(e))
            }
            is StripWatcher.Step.Translate -> {
                val p = prep()
                val out = translate(listOf(if (p.icons.isEmpty()) s.text else p.text)).firstOrNull()?.takeIf { it.isNotBlank() }
                if (out == null) { topLeft.failed(s.text); keep(ScreenItemBoard.Kind.TOP_LEFT, area, crop, region); false }
                else {
                    val t = withIcons(out, p); topLeft.translated(s.text, t)
                    val e = TopLeftHint.element(lines, t, p.icons)
                    if (e == null) false else place(ScreenItemBoard.Kind.TOP_LEFT, area!!, crop, region, listOf(e))
                }
            }
        }
    }

    private suspend fun choiceStep(lines: List<LiveLine>, crop: LumaPlane, region: LiveRegion, nowMs: Long): Boolean {
        val rows = ChoiceMenu.rows(lines)
        if (rows.isEmpty()) return missing(ScreenItemBoard.Kind.CHOICE, crop, region, nowMs)
        val area = rows.mapNotNull { it.box }.reduce(LiveBox::union)
        val ask = choices.unknown(rows)
        if (ask.isNotEmpty()) {
            val out = runCatching { translate(ask.map { it.text }) }.getOrNull().orEmpty()
            ask.forEachIndexed { i, row -> choices.translated(row, out.getOrNull(i)) }
        }
        val els = choices.elements(rows)
        if (els.isEmpty()) { keep(ScreenItemBoard.Kind.CHOICE, area, crop, region); return false }
        return place(ScreenItemBoard.Kind.CHOICE, area, crop, region, els)
    }

    // ---- tahta ----

    private fun trace(crop: LumaPlane, region: LiveRegion, box: LiveBox) = MapCardKeeper.trace(crop, region, box)

    /** Tür görüldü, öğeleri değişir; kutusu az oynayan aynı öğe eskisiyle kalır. true: TV listesi değişti. */
    private fun place(kind: ScreenItemBoard.Kind, area: LiveBox, crop: LumaPlane, region: LiveRegion, els: List<GameElement>): Boolean {
        val old = placed[kind]
        val use = if (old != null && old.size == els.size && old.zip(els).all { (o, e) -> e.near(o) }) old else els
        placed[kind] = use
        val items = use.map { it.item() }
        val changed = board.items(kind) != items
        board.seen(kind, area, trace(crop, region, area), items)
        return changed
    }

    /** Tür görüldü ama yeni öğe yok: gösterilen öğe durur (histerezis sayacı sıfırlanır). */
    private fun keep(kind: ScreenItemBoard.Kind, area: LiveBox?, crop: LumaPlane, region: LiveRegion) {
        if (area == null || board.items(kind).isEmpty()) return
        board.seen(kind, area, trace(crop, region, area))
    }

    /** Bu okumada tür yok: ortak histerezis. true: kalktı. */
    private fun missing(kind: ScreenItemBoard.Kind, crop: LumaPlane, region: LiveRegion, nowMs: Long): Boolean {
        val area = board.area(kind) ?: return false
        if (!board.missing(kind, trace(crop, region, area), nowMs)) return false
        placed.remove(kind)
        return true
    }

    private fun drop(kind: ScreenItemBoard.Kind): Boolean { placed.remove(kind); return board.drop(kind) }

    companion object {
        /** Menü ekranı görüldükten sonra açık sayılan süre. */
        const val MENU_OPEN_MS = 5_000L
        /** Alt şerit (mesaj/arama kartı, görev şeridi) okuması. */
        val BAND_REGION = LiveRegion(0.70, 1.0, 0.08, 1.0)
        const val BAND_MS = 1_000L
        /** Sayaç bu kadar görülmezse ana okumada karartılmaz (alt şerit kapısının bekleme süresinden uzun). */
        const val TIMER_MS = 6_000L

        /** Satır kutunun içinde mi (0,02 payla). */
        fun insideBox(b: LiveBox, p: LiveBox) = b.left >= p.left - 0.02 && b.right <= p.right + 0.02 && b.top >= p.top - 0.02 && b.bottom <= p.bottom + 0.02

        /** Harita kartı aranırken sağ alttaki mesaj kartı satırları atılır. */
        fun outsideCorner(lines: List<LiveLine>): List<LiveLine> =
            lines.filterNot { l -> l.box?.let { it.left >= GameCards.CORNER_LEFT && it.top >= GameCards.CORNER_TOP } == true }
    }
}
