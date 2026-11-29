// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.link.IconPlaceholders
import com.ninotranslator.core.link.LinkIcon
import com.ninotranslator.core.packs.PackKey
import com.ninotranslator.core.reading.live.ButtonIcons
import com.ninotranslator.core.reading.live.IconPixels
import com.ninotranslator.core.reading.live.LiveLine
import com.ninotranslator.core.pool.PoolLineFilter
import com.ninotranslator.core.pool.SharedPool
import com.ninotranslator.core.reading.live.FrameTrace
import com.ninotranslator.core.reading.live.GameNotices
import com.ninotranslator.core.reading.live.Gta6Hints
import com.ninotranslator.core.reading.live.Gta6SubtitleRules
import com.ninotranslator.core.reading.live.LiveBox
import com.ninotranslator.core.reading.live.LiveClock
import com.ninotranslator.core.reading.live.LiveText
import com.ninotranslator.core.reading.live.LiveRegion
import com.ninotranslator.core.reading.live.LumaPlane
import com.ninotranslator.core.reading.live.MapCardKeeper
import com.ninotranslator.core.reading.live.MapCardText
import com.ninotranslator.core.reading.live.MapCards
import com.ninotranslator.core.reading.live.MapState
import com.ninotranslator.core.reading.live.PhoneFixedTurkish
import com.ninotranslator.core.reading.live.PhoneLayout
import com.ninotranslator.core.reading.live.PhoneKeeper
import com.ninotranslator.core.reading.live.PhoneLocator
import com.ninotranslator.core.reading.live.PhoneMessage
import com.ninotranslator.core.reading.live.PhoneMessageMemory
import com.ninotranslator.core.reading.live.PhoneRect
import com.ninotranslator.core.reading.live.PhoneScreen
import com.ninotranslator.core.reading.live.PhoneText
import com.ninotranslator.core.reading.live.QuestStrip
import com.ninotranslator.core.reading.live.SubtitleEcho
import com.ninotranslator.core.reading.live.RegionTrace
import com.ninotranslator.core.reading.live.RgbImage
import com.ninotranslator.core.reading.live.ScreenItemBoard
import com.ninotranslator.core.reading.live.TaskStripLine
import com.ninotranslator.core.reading.live.TickingClock
import com.ninotranslator.core.reading.live.TraceReadGate
import com.ninotranslator.core.translation.TargetLanguage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * GTA 6 oyun içi telefon ve harita kartı (okuma.md 9–10, servis.md 3.6). Yalnız [active] iken (havuz öncelikli oyun
 * ya da oyun henüz bilinmiyorken havuz dilinde) ve "Ekranı çevir" sonuçları ekranda değilken çalışır. Çeviriler TV'ye
 * tek liste olarak, altyazıyı silmeden 120 sn süreli katman olarak gider ([ScreenChannel]). Telefon paneli ve harita
 * kartının kalkması ortak histerezisle ([ScreenItemBoard]): 3 kaçırılan okuma + 4 sn + bölge görüntüsel değişimi.
 *
 * Aynı tahtada NinoCore'un ekran öğeleri de durur (okuma-hatti §12–§14): alt şerit okuması ([BAND_REGION], 1 sn'de bir,
 * arama sayacı izden karartılır) sağ alttaki mesaj/arama kartını ve görev şeridini, harita okuması sağ üst bildirimi
 * (`Map updated`) ve seçim menüsünü verir. Hepsi kendi `screen` öğesidir; kalkmaları aynı histerezisle.
 */
class GtaReader(
    private val scope: CoroutineScope,
    private val clock: LiveClock,
    private val reader: SharedReader,
    private val channel: ScreenChannel,
    private val pool: SharedPool?,
    private val target: TargetLanguage,
    filesDir: File,
    private val active: () -> Boolean,
    /** Oyun GTA 6 olarak biliniyor (havuz öncelikli): "her zaman atılan" satır kuralları ve havuza zorla sorma. */
    private val poolFirst: () -> Boolean,
    private val blocked: () -> Boolean,
    private val game: () -> String?,
    private val sharePool: () -> Boolean,
    /** Cihaz çevirmeni (her mesaj en çok 60 sn). */
    private val deviceTranslate: suspend (String) -> String?,
    /** Telefon ya da GTA 6'ya özgü yazı görüldü: oyun GTA 6 sayılır. */
    private val onGta6Seen: () -> Unit,
    /** Altyazı kuralları değişti (telefon yeri): okuma döngüsü ayarı yenilensin. */
    private val onRulesChanged: () -> Unit,
    /** Görev şeridi çizgisi (okuma döngüsünün ayarından); null: sınır yok, şerit aranmaz. */
    private val taskLine: () -> Double? = { TaskStripLine.DEFAULT },
) {
    val rules = Gta6SubtitleRules()
    val mapState = MapState()
    private val locator = PhoneLocator()
    /** Bütün ekran öğeleri (telefon, harita kartı, mesaj/arama kartı, görev şeridi, köşeler) ve kalkma histerezisleri. */
    private val board = ScreenItemBoard()
    private val phoneKeeper = PhoneKeeper(board)
    private val panel get() = phoneKeeper.panel
    private val motion get() = phoneKeeper.motion
    private val memory = PhoneMessageMemory(File(filesDir, PhoneMessageMemory.DIR), target.code)
    private val session = ConcurrentHashMap<String, String>()
    private val cards = MapCardKeeper(board = board)
    /** Harita kartının emir satırı simgesi (kart anahtarıyla; ilk bulunan kalır, TV'ye her okumada yeniden gitmesin). */
    private val cardIcons = ConcurrentHashMap<String, List<LinkIcon>>()
    /** Kartlar, görev şeridi, sağ üst bildirim, seçim menüsü (aynı tahtada). */
    private val notices = GameNotices(board, { texts -> translateAll(texts, offer = false) }, target.isTurkish, ::looksTarget, target.code)
    private val bandGate = TraceReadGate()
    private val bandBusy = AtomicBoolean(false)
    private val deviceSlots = Semaphore(2)

    private val phoneBusy = AtomicBoolean(false)
    private val mapBusy = AtomicBoolean(false)
    @Volatile private var lastLocateAt = Long.MIN_VALUE / 2
    @Volatile private var lastPhoneReadAt = Long.MIN_VALUE / 2
    @Volatile private var lastMapAt = Long.MIN_VALUE / 2
    @Volatile private var lastBandAt = Long.MIN_VALUE / 2
    /** Ekrandaki altyazı (görev şeridi süzgeci). */
    @Volatile private var subtitle: Pair<String, LiveBox?>? = null
    @Volatile private var phone: PhoneRect? = null
    @Volatile private var lastRgb: RgbImage? = null
    @Volatile private var lastBlackout: LiveBox? = null
    @Volatile private var stopped = false

    /** Okuma döngüsünün GTA 6 satır süzgeci (kutu kareye göre). */
    val dropLine: (String, LiveBox?) -> Boolean = { text, box -> active() && rules.drop(text, box, clock.nowMs(), darkOnLight(box), gta6 = poolFirst()) }

    /** Okumadan önce siyaha boyanacak telefon kısmı ve arama sayacı (ilerledikçe yeniden okuma olmasın). */
    fun blackout(): List<LiveBox> {
        if (!active()) return emptyList()
        val now = clock.nowMs()
        return listOfNotNull(rules.blackout(now), notices.timerBox(now))
    }

    /** Ekrandaki altyazı değişti (görev şeridi altyazının tekrarını almaz). */
    fun onSubtitle(text: String?, box: LiveBox?, translation: String? = null) {
        subtitle = text?.let { it to box }
        shownTranslation = translation?.takeIf { text != null }
        // Ekrandaki öğelerden biri bu altyazının kopyasıysa hemen kalksın.
        if (text != null && !stopped && echoFiltered(board.list()).size != board.list().size) publish()
    }

    @Volatile private var shownTranslation: String? = null

    /** TV'ye gitmeden son süzgeç: altyazının kutusundaki ya da çevirisiyle aynı yazılı öğeler atılır ([SubtitleEcho]). */
    private fun echoFiltered(list: List<Map<String, Any?>>): List<Map<String, Any?>> {
        if (list.isEmpty()) return list
        val now = clock.nowMs()
        val boxes = listOfNotNull(subtitle?.second, rawSubtitle?.takeIf { now - it.third <= RAW_SUBTITLE_MS }?.second)
        return SubtitleEcho.drop(list, boxes, listOfNotNull(shownTranslation))
    }

    /** Altyazı bölgesinde o an okunan satır (henüz çevrilmemiş olabilir); kutu kareye göre. */
    @Volatile private var rawSubtitle: Triple<String, LiveBox?, Long>? = null

    /**
     * Ana döngünün okuduğu altyazı: görev şeridi bunu da altyazı sayar. Yalnız gösterilen satıra bakılınca çevirisi
     * geciken yeni satır şerit sanılıp ortada ikinci kez (vurgulu) çıkıyordu (4.5.1 bildirimleri).
     */
    fun onRawSubtitle(text: String?, box: LiveBox?) {
        rawSubtitle = text?.takeIf { it.isNotBlank() }?.let { Triple(it, box, clock.nowMs()) }
    }

    /** Şeridin dışarıda bırakacağı altyazı: gösterilen satır + son 3 sn içinde okunan satır (ikisi birleşik). */
    private fun subtitleForStrip(now: Long): Pair<String, LiveBox?>? {
        val shown = subtitle
        val raw = rawSubtitle?.takeIf { now - it.third <= RAW_SUBTITLE_MS }?.let { it.first to it.second }
        if (shown == null) return raw
        if (raw == null || raw.first == shown.first) return shown
        val box = listOfNotNull(shown.second, raw.second).takeIf { it.isNotEmpty() }?.reduce(LiveBox::union)
        return (shown.first + "\n" + raw.first) to box
    }

    /** Altyazı okunmasın mı (harita açık). */
    fun subtitlesSuppressed(): Boolean = active() && mapState.mapOpen(clock.nowMs())

    @Volatile private var noChromaLogged = false

    fun offer(frame: VideoFrame) {
        if (stopped) return
        if (!active() || blocked()) {
            if (!board.isEmpty() || phoneKeeper.area != null || cards.hold.showing) { phoneKeeper.drop(); board.reset(); notices.reset(); publish() }
            return
        }
        val now = clock.nowMs()
        offerMap(frame, now)
        offerBand(frame, now)
        val c = frame.chroma ?: run {
            // Renk yoksa telefon aranmaz; sorun bildiriminde görünsün diye oturumda bir kez yazılır.
            if (!noChromaLogged) { noChromaLogged = true; android.util.Log.w("Nino", "GTA: karede renk düzlemi yok, telefon mesajları okunamıyor") }
            return
        }
        // Harita ya da menü açık: telefon paneli hemen kalkar.
        if (mapState.phoneBlocked(now)) { if (phoneKeeper.drop()) publish(); return }
        if (now - lastLocateAt < LOCATE_MS) return
        lastLocateAt = now
        val rgb = RgbImage.fromYuv(frame.luma, frame.stride, frame.width, frame.height, c.u, c.v, c.rowStride, c.pixelStride)
        lastRgb = rgb
        val p = locator.locate(rgb, now)
        phone = p
        rules.onPhone(p?.box, now)
        val bo = rules.blackout(now)
        if (bo != lastBlackout) { lastBlackout = bo; onRulesChanged() }
        if (p == null) { phoneMissing(frame, now); return }
        motion.onPhone(p.box)
        val interval = if (panel.shown.isEmpty()) READ_EMPTY_MS else READ_SHOWN_MS
        if (now - lastPhoneReadAt < interval || !phoneBusy.compareAndSet(false, true)) return
        lastPhoneReadAt = now
        val crop = frame.copyRegion(LiveRegion(p.box.top, p.box.bottom, p.box.left, p.box.right))
        if (crop == null) { phoneBusy.set(false); return }
        scope.launch { try { readPhone(p, crop, rgb, now) } finally { phoneBusy.set(false) } }
    }

    /**
     * Telefon bu karede bulunamadı: tutulan panel varsa okuma sıklığında bir kaçırma sayılır; iz telefonun son
     * dikdörtgeninden alınır (kare yalnız bu çağrıda geçerli).
     */
    private fun phoneMissing(frame: VideoFrame, now: Long) {
        val area = phoneKeeper.area ?: return
        if (now - lastPhoneReadAt < READ_SHOWN_MS) return
        lastPhoneReadAt = now
        val trace = frame.copyRegion(LiveRegion(area.top, area.bottom, area.left, area.right))?.let { FrameTrace.grid(it) }
        if (phoneKeeper.missed(trace, now)) publish()
    }

    private suspend fun readPhone(p: PhoneRect, crop: LumaPlane, rgb: RgbImage, now: Long) {
        val lines = reader.read(crop) ?: return
        val trace = FrameTrace.grid(crop)
        val screen = PhoneText.parse(lines) { b -> rgb.bubble(PhoneLayout.toFrame(p.box, b)) }
        // Yalnız gerçekten telefon ekranı okunduysa oyun GTA 6 sayılır (beyaz bir dikdörtgen yetmez).
        if (screen is PhoneScreen.Chat || screen is PhoneScreen.ChatList || screen is PhoneScreen.App) onGta6Seen()
        when (screen) {
            // Harita ekranı ya da sohbet listesi (ekran türü değişti): panel hemen kalkar.
            PhoneScreen.MapScreen -> { mapState.onMapSeen(now); phoneKeeper.drop(); publish() }
            PhoneScreen.ChatList -> if (phoneKeeper.drop()) publish()
            // Okunamadı: kaçırma (ortak histerezis), tek kaçırılan okuma silmez.
            PhoneScreen.Nothing -> if (phoneKeeper.missed(trace, now)) publish()
            is PhoneScreen.App -> {
                val tr = translateAll(screen.lines.map { it.text })
                rules.onMessages(screen.lines.map { it.text }, now)
                phoneKeeper.show(p.box, trace, PhoneLayout.app(p.box, screen.lines.zip(tr).mapNotNull { (m, t) -> t?.let { m to it } }))
                publish()
            }
            is PhoneScreen.Chat -> {
                rules.onMessages(screen.messages.map { it.text }, now)
                when (val step = phoneKeeper.onChat(screen, p.box, trace, now)) {
                    PhoneKeeper.Step.None -> Unit
                    PhoneKeeper.Step.Cleared -> publish()
                    is PhoneKeeper.Step.Show -> showChat(p, trace, step.title, step.messages)
                }
            }
        }
    }

    private suspend fun showChat(p: PhoneRect, trace: RegionTrace, title: String, msgs: List<PhoneMessage>) {
        val tr = translateAll(msgs.map { it.text })
        val pairs = msgs.zip(tr).mapNotNull { (m, t) -> t?.let { m to it } }
        phoneKeeper.show(p.box, trace, PhoneLayout.chat(p.box, title, pairs, motion.offsetX, motion.offsetY))
        publish()
    }

    /**
     * Mesaj çevirisi sırası: sabit sözlük (Türkçe) → havuz → kalıcı hafıza → oturum hafızası → havuz sunucusu (bilinmeyenler
     * tek istekte, ilk bilinmeyenden önceki 4 mesaj bağlam) → cihaz çevirmeni (aynı anda en çok 2, her biri 60 sn).
     * [offer] kapalıysa (kartlar, şerit, köşeler; ek alanlar gibi) bilinmeyenler ortak havuza önerilmez.
     */
    private suspend fun translateAll(texts: List<String>, offer: Boolean = true): List<String?> {
        val out = arrayOfNulls<String>(texts.size)
        val g = game()
        for ((i, t) in texts.withIndex()) out[i] = known(t)
        val unknown = texts.indices.filter { out[it] == null }
        if (unknown.isEmpty()) return out.toList()
        if (offer && target.isTurkish && sharePool()) unknown.forEach { pool?.offer(texts[it], g) }
        val p = pool
        if (p != null) {
            val first = unknown.first()
            val ctx = texts.subList(maxOf(0, first - 4), first)
            val answers = runCatching { p.askMany(unknown.map { texts[it] }, target.code, g, ctx, force = poolFirst()) }.getOrNull()
            answers?.forEachIndexed { j, a -> if (!a.isNullOrBlank()) { out[unknown[j]] = a; remember(texts[unknown[j]], a) } }
        }
        val rest = unknown.filter { out[it] == null }
        rest.map { i ->
            scope.async {
                deviceSlots.withPermit {
                    withTimeoutOrNull(DEVICE_MS) { runCatching { deviceTranslate(texts[i]) }.getOrNull() }
                }?.let { out[i] = it; remember(texts[i], it) }
            }
        }.awaitAll()
        return out.toList()
    }

    private fun known(t: String): String? {
        if (target.isTurkish) PhoneFixedTurkish.get(t)?.let { return it }
        PackKey.of(PoolLineFilter.clean(t))?.let { k -> pool?.lookup(target.code, k)?.let { return it } }
        memory.get(t)?.let { return it }
        return session[t]
    }

    private fun remember(t: String, tr: String) { session[t] = tr; memory.put(t, tr) }

    // ---- harita kartı ----

    private fun offerMap(frame: VideoFrame, now: Long) {
        if (now - lastMapAt < mapState.cardIntervalMs(now) || !mapBusy.compareAndSet(false, true)) return
        lastMapAt = now
        val crop = frame.copyRegion(MapCards.READ_REGION)
        if (crop == null) { mapBusy.set(false); return }
        scope.launch { try { readMap(crop, now) } finally { mapBusy.set(false) } }
    }

    private suspend fun readMap(crop: LumaPlane, now: Long) {
        val lines = reader.read(crop) ?: return
        val r = MapCards.READ_REGION
        val all = lines.map { it.copy(box = it.box?.let(r::toFrame)) }
        val texts = all.map { it.text }
        // Açık telefonun içindeki yazı harita kartı değildir; altyazı okuyucusunun satırı da (çift altyazı, 4.5.4).
        val t = clock.nowMs()
        val raw = rawSubtitle?.takeIf { t - it.third <= RAW_SUBTITLE_MS }
        val frameLines = MapCards.withoutSubtitle(
            all.filterNot { l -> l.box?.let { rules.insidePhone(it, t) } == true },
            listOfNotNull(subtitle?.second, raw?.second),
            listOfNotNull(subtitle?.first, raw?.first),
        )
        if (Gta6Hints.looksLikeGta6(texts)) onGta6Seen()
        if (Gta6Hints.isMapScreen(texts)) mapState.onMapSeen(now)
        // Sağ üst bildirim ve seçim menüsü; harita ya da menü açıkken çevrilmez.
        if (notices.wide(frameLines, crop, r, now, menuOpen = mapState.phoneBlocked(now)) && !stopped) publish()
        // Sağ alttaki mesaj kartı harita kartı sayılmaz.
        val card = MapCards.find(GameNotices.outsideCorner(frameLines))
        if (card == null) {
            // Kalkma histerezisi: tek kaçırılan okuma kartı silmez; görüntü değişmeden kart durur.
            if (cards.missing(crop, r, now)) publish()
            return
        }
        val tr = cards.seen(card, crop, r) { c -> translateCard(c, IconPixels.of(crop, r)) } ?: return
        // Alt satırlar (GOAL, SECURITY …) ve emir satırı da kartın kutusunda: çeviri onların altına yazılır.
        val area = card.fullBox
        val (frameTop, frameBottom) = MapCards.frame(crop, r, area)
        val rows = card.sentences.size + (if (card.title != null) 1 else 0) + maxOf(0, tr.lines().size - 1 - (if (card.title != null) 1 else 0))
        val (box, lh) = MapCards.place(area, rows, frameTop, frameBottom)
        board.show(ScreenItemBoard.Kind.MAP, listOf(MapCards.item(box, lh, tr, cardIcons[card.key].orEmpty())))
        publish()
    }

    /**
     * Harita kartı (NinoCore 5990f11): emirle başlayan başlık ve alttaki emir satırı cümle düzeninde gider (`Rob Vicki's
     * boss`; her sözcüğü büyük `Rob` ad sanılıyordu); özel adlar kaynaktaki yazımıyla büyür (`VICKI'NİN`); çevirmen
     * değiştirmeden döndürdüyse özgün yazı kalır. Emir satırının başındaki tuş simgesi `⟦T1⟧` ile öğeye gider.
     */
    private suspend fun translateCard(c: MapCardText, image: IconPixels): String? {
        val p = MapCards.parts(c)
        val all = p.all
        val got = translateAll(all)
        val map = all.indices.associate { all[it] to got.getOrNull(it) }
        val icon = c.command?.let { commandIcon(c, image) }
        if (icon != null) cardIcons[c.key] = listOf(icon)
        return MapCards.compose(c, p, map, target.code, icon?.let { IconPlaceholders.tag(it.id) })
    }

    /** Emir satırının başındaki tuş simgesi: görüntüden, yoksa kırıntıdan (`A`/`△` üçgen), o da yoksa kesilmiş görüntü. */
    private fun commandIcon(c: MapCardText, image: IconPixels): LinkIcon? {
        val b = c.commandBox ?: return null
        ButtonIcons.find(image, LiveLine(c.command!!, b)).firstOrNull()?.takeIf { it.wordIndex == 0 && (it.name != null || it.png != null) }?.let { f ->
            return LinkIcon("T1", f.name, f.png?.let { java.util.Base64.getEncoder().encodeToString(it) })
        }
        val crumb = c.commandCrumb ?: return null
        val name = ButtonIcons.name(crumb) ?: if (crumb in setOf("A", "Δ", "∆")) "triangle" else null
        if (name != null) return LinkIcon("T1", name)
        val side = b.height * 1.3
        val wide = side * image.height / image.width * (image.region.width / image.region.height)
        val glyph = LiveBox(maxOf(0.0, b.left - wide - 0.003), b.midY - side / 2, b.left - 0.002, b.midY + side / 2)
        return ButtonIcons.png(image, glyph)?.let { LinkIcon("T1", png = java.util.Base64.getEncoder().encodeToString(it)) }
    }

    // ---- alt şerit: mesaj/arama kartı ve görev şeridi ----

    private fun offerBand(frame: VideoFrame, now: Long) {
        if (now - lastBandAt < GameNotices.BAND_MS || !bandBusy.compareAndSet(false, true)) return
        lastBandAt = now
        val crop = frame.copyRegion(GameNotices.BAND_REGION)
        // İz aynıysa (arama sayacı karartılmış) okunmaz: sayaç ilerledi diye yeniden okuma yok.
        if (crop == null || !bandGate.shouldRead(TickingClock.trace(crop, notices.clockMasks), now)) { bandBusy.set(false); return }
        val line = taskLine()
        // Görev şeridindeki vurgu rengi için şeridin ortası renkli kopyalanır (renk yoksa vurgu aranmaz).
        val color = frame.chroma?.let { c ->
            line ?: return@let null
            val strip = QuestStrip.box(line)
            val rect = FrameTrace.crop(LiveRegion(strip.top, strip.bottom, strip.left, strip.right).clamped(), frame.width, frame.height) ?: return@let null
            val region = LiveRegion(rect.top.toDouble() / frame.height, (rect.top + rect.height).toDouble() / frame.height,
                rect.left.toDouble() / frame.width, (rect.left + rect.width).toDouble() / frame.width)
            runCatching { region to RgbImage.fromYuvRect(frame.luma, frame.stride, c.u, c.v, c.rowStride, c.pixelStride, rect) }.getOrNull()
        }
        scope.launch { try { readBand(crop, line, color, now) } finally { bandBusy.set(false) } }
    }

    private suspend fun readBand(crop: LumaPlane, line: Double?, color: Pair<LiveRegion, RgbImage>?, now: Long) {
        val read = reader.read(crop)
        if (read == null) { bandGate.forget(); return }
        val r = GameNotices.BAND_REGION
        val timerBefore = notices.timerBox(now)
        val sub = subtitleForStrip(now)
        val changed = notices.band(read.map { it.copy(box = it.box?.let(r::toFrame)) }, crop, r, now, line, sub?.first, sub?.second,
            rules.phoneActive(now), color, phone = rules.blackout(now))
        if (stopped) return
        if (notices.timerBox(now) != timerBefore) onRulesChanged()
        if (changed) publish()
    }

    /** PS5'in hedef dildeki kendi yazısı (çevrilmez). */
    private fun looksTarget(text: String): Boolean = target.isTurkish && LiveText.hasTurkishLetters(text)

    private fun publish() {
        val list = echoFiltered(board.list())
        runCatching {
            val kinds = board.byKind().filterValues { items -> items.any { it in list } }.keys.mapTo(HashSet()) { it.name }
            com.ninotranslator.mobile.support.CaptionWatch.diag.onOverlay(kinds, subtitle != null)
        }
        channel.setOverlay(list)
        LiveStatus.update { val on = list.isNotEmpty(); if (it.gameOverlayActive == on) it else it.copy(gameOverlayActive = on) }
    }

    /** Açık zeminde koyu yazı (mesaj balonu): yalnız telefon açıkken bakılır. */
    private fun darkOnLight(box: LiveBox?): Boolean {
        if (box == null || !rules.phoneActive(clock.nowMs())) return false
        val avg = lastRgb?.average(box) ?: return false
        val l = (((avg shr 16) and 0xFF) * 299 + ((avg shr 8) and 0xFF) * 587 + (avg and 0xFF) * 114) / 1000
        return l >= 170
    }

    fun stop() {
        stopped = true
        phoneKeeper.drop(); board.reset(); notices.reset()
        channel.setOverlay(emptyList())
    }

    companion object {
        const val LOCATE_MS = 150L
        const val RAW_SUBTITLE_MS = 3_000L
        const val READ_EMPTY_MS = 600L
        const val READ_SHOWN_MS = 1_000L
        const val DEVICE_MS = 60_000L
    }
}
