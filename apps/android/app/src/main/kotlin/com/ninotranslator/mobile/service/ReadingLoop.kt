// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.link.IconPlaceholders
import com.ninotranslator.core.link.LinkIcon
import com.ninotranslator.core.reading.live.ChromaCrop
import com.ninotranslator.core.reading.live.FrameTrace
import com.ninotranslator.core.reading.live.IconPixels
import com.ninotranslator.core.reading.live.LiveBox
import com.ninotranslator.core.reading.live.LiveClock
import com.ninotranslator.core.reading.live.LiveDecision
import com.ninotranslator.core.reading.live.LiveLine
import com.ninotranslator.core.reading.live.LiveNoiseFilter
import com.ninotranslator.core.reading.live.LiveReading
import com.ninotranslator.core.reading.live.LiveRegion
import com.ninotranslator.core.reading.live.LiveShow
import com.ninotranslator.core.reading.live.LiveShowKind
import com.ninotranslator.core.reading.live.LiveStabilizer
import com.ninotranslator.core.reading.live.LiveText
import com.ninotranslator.core.reading.live.LiveTranslation
import com.ninotranslator.core.reading.live.LiveTranslationQueue
import com.ninotranslator.core.reading.live.LumaPlane
import com.ninotranslator.core.reading.live.ReadThrottle
import com.ninotranslator.core.reading.live.SpeakerPrefix
import com.ninotranslator.core.reading.live.SubtitleBand
import com.ninotranslator.core.reading.live.SubtitleIcons
import com.ninotranslator.core.reading.live.of
import com.ninotranslator.core.reading.live.TaskStripLine
import com.ninotranslator.core.reading.live.UnchangedRegionGate
import com.ninotranslator.core.translation.LineResult
import com.ninotranslator.core.translation.TargetLanguage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** Yazı tanıma: gri kırpmadan satırlar (kutular kırpmaya göre, 0–1). Hata atabilir. */
fun interface TextReader {
    suspend fun read(image: LumaPlane): List<LiveLine>
}

/** Okuma döngüsünün o anki ayarları. Hizmet ayar değişince yenisini koyar. */
data class LoopConfig(
    /** Kullanıcının altyazı bölgesi. */
    val region: LiveRegion = LiveRegion.BOTTOM,
    /** Bu oyunda öğrenilmiş altyazı şeridi (yoksa null). */
    val band: SubtitleBand? = null,
    /** Öğrenilmiş kutuların boyları (görev şeridi çizgisi için). */
    val bandHeights: List<Double> = emptyList(),
    /** Havuz öncelikli oyun (GTA 6): görev şeridi çizgisi en çok 0.935. */
    val poolFirstGame: Boolean = false,
    val fastDetection: Boolean = false,
    val showSpeakerNames: Boolean = true,
    val target: TargetLanguage = TargetLanguage.TR,
    /** Harita ekranı açıkken (GTA 6) altyazı okunmaz. */
    val subtitlesSuppressed: Boolean = false,
    /** Okumadan önce siyaha boyanan kare kutuları (oyun içi telefon; okuma.md 9). */
    val blackout: List<LiveBox> = emptyList(),
    /** true dönen satır altyazı sayılmaz (GTA 6 kuralları); kutu kareye göre. */
    val dropLine: ((String, LiveBox?) -> Boolean)? = null,
) {
    /** Okunan bölge: öğrenilen şerit yalnız daraltır (okuma.md 3). */
    val readRegion: LiveRegion get() = (band?.narrow(region) ?: region).clamped()
    val taskLine: Double? get() = TaskStripLine.compute(band, bandHeights, poolFirstGame)
}

/** Gösterilecek satır (TV'ye ve telefona). [box] karenin oranında İngilizce altyazının yeri. */
data class ShownLine(
    val id: Int,
    val source: String,
    /**
     * Gösterilecek çeviri (konuşan adı ayarı ve sağdan sola işaretleri uygulanmış). Tuş simgeleri okunur biçimde
     * (`[→]`): telefon ekranı, geçmiş ve durum bunu görür.
     */
    val text: String,
    val durationMs: Long,
    val replacesPrevious: Boolean,
    val kind: LiveShowKind,
    val fromPack: Boolean,
    val origin: LineResult.Origin?,
    /** Paket satırında paket kimliği, motor satırında motor adı. */
    val engine: String?,
    val box: LiveBox?,
    /** Kareden gösterime geçen süre (ms); bilinmiyorsa null. */
    val latencyMs: Long?,
    /** Çeviri süresi (ms); paket ve geri getirilen satırda null. */
    val translateMs: Long?,
    /** TV'ye giden metin: tuş simgeleri `⟦T1⟧` yer tutucusuyla ([icons]); simgesizse [text]. */
    val tvText: String = text,
    /** [tvText]teki yer tutucuların simgeleri (protokol `icons`). */
    val icons: List<LinkIcon> = emptyList(),
)

/**
 * Kareden gösterime okuma döngüsü (servis.md 3.1-3.3, okuma.md 1-6): saniyede en çok 5 okuma, değişmeyen bölge
 * kapısı, süzgeç → sabitleyici → bekletme sırası → çeviri → [Listener].
 *
 * [scope] tek iş parçacıklı olmalıdır (süzgeç, sabitleyici ve sıra tek iş parçacığında çalışır). [offerFrame]
 * herhangi bir iş parçacığından çağrılabilir; kareyi çağrının içinde kopyalar. [translate] ağır işi kendi
 * iş parçacığında yapmalıdır.
 */
class ReadingLoop(
    private val scope: CoroutineScope,
    private val clock: LiveClock,
    private val reader: TextReader,
    private val translate: suspend (String) -> LineResult?,
    private val listener: Listener,
    private val log: (String) -> Unit = {},
    private val ocrTimeoutMs: Long = OCR_TIMEOUT_MS,
    /** Satır pakette var mı: paketteki satır bekletilmeden çevrilir (okuma.md 6). */
    private val inPack: (String) -> Boolean = { false },
) {
    interface Listener {
        /** Okunan ham satırlar ve süzülmüş okuma (oyun ipuçları, kanca). */
        fun onReading(raw: List<LiveLine>, reading: LiveReading, region: LiveRegion) {}
        fun onShow(line: ShownLine)
        /** Ekrandaki satır kalktı; [id] son gösterilenin numarası. */
        fun onClear(id: Int)
        fun onTranslationFailed(source: String) {}
    }

    @Volatile var config: LoopConfig = LoopConfig()
        set(value) {
            val regionChanged = value.readRegion != field.readRegion || value.fastDetection != field.fastDetection
            field = value
            if (regionChanged) scope.launch { resetGate() }
        }

    private val throttle = ReadThrottle(MIN_READ_INTERVAL_MS)
    private val filter = LiveNoiseFilter(log)
    private val stabilizer = LiveStabilizer()
    private var gate = UnchangedRegionGate(false)
    private var gateFast = false
    private var lastLines: List<LiveLine> = emptyList()
    private var nextId = 0
    private var lastShownId: Int? = null
    @Volatile private var stopped = false

    private class Pending(val box: LiveBox?, val frameAt: Long)
    private class Done(val result: LineResult, val ms: Long, val icons: List<LinkIcon> = emptyList())
    private val pending = Lru<String, Pending>(32)
    private val results = Lru<String, Done>(32)
    /** Son çevir/geri getir kararının görüntüsü (tuş simgesi araması; yalnız en sonuncusu tutulur). */
    private var shot: SubtitleIcons.Shot? = null
    /** Yer tutuculu metnin anahtarı → okunan satır (havuz yükseltmesi yer tutuculu kaynakla gelir). */
    private val placeholderSources = Lru<String, String>(32)

    /** Okumalar (tanı/test). */
    @Volatile var readings = 0; private set
    @Volatile var ocrRuns = 0; private set

    private val queue = LiveTranslationQueue(
        scope = scope,
        clock = clock,
        translate = { text -> translateOne(text) },
        inPack = { runCatching { inPack(it) }.getOrDefault(false) },
        onShow = ::onQueueShow,
        onFailed = ::onQueueFailed,
    )

    /** Kare geldi. Okuma sırası değilse false (kare atlandı). */
    fun offerFrame(frame: VideoFrame): Boolean {
        if (stopped) return false
        val cfg = config
        val region = cfg.readRegion
        val rect = FrameTrace.crop(region, frame.width, frame.height) ?: return false
        if (frame.stride < frame.width || frame.luma.capacity() < frame.stride * (frame.height - 1) + frame.width) return false
        val now = clock.nowMs()
        synchronized(throttle) { if (!throttle.tryStart(now)) return false }
        val crop = try {
            copyCrop(frame, rect.left, rect.top, rect.width, rect.height).also { paint(it, region, cfg.blackout) }
        } catch (e: Exception) {
            synchronized(throttle) { throttle.finish() }
            return false
        }
        // Tuş simgesinin rengi için yarım çözünürlüklü renk düzlemleri (kaynak vermiyorsa gri kırpma yeter).
        val chroma = frame.chroma?.let { c -> runCatching { copyChroma(c, rect.left, rect.top, rect.width, rect.height) }.getOrNull() }
        val at = frame.timestampMs
        scope.launch {
            try { process(crop, region, cfg, at, chroma) } finally { synchronized(throttle) { throttle.finish() } }
        }
        return true
    }

    /** Arka planda gelen daha iyi havuz çevirisi: satır hâlâ ekrandaysa yerinde değişir. */
    fun improve(result: LineResult) {
        scope.launch {
            if (stopped) return@launch
            // Simgeli satırın yükseltmesi yer tutuculu kaynakla gelir: okunan satıra döner, yer tutucular korunur.
            val raw = placeholderSources.get(LiveText.key(result.source))
            val old = raw?.let { results.get(LiveText.key(it)) }
            val source = raw ?: result.source
            val text = if (old != null && old.icons.isNotEmpty()) IconPlaceholders.ensure(result.text.trim(), old.icons.map { it.id }, config.target.code) else result.text
            results.put(LiveText.key(source), Done(result.copy(source = source, text = text), 0, old?.icons.orEmpty()))
            queue.improve(source, text)
        }
    }

    /** Düzenli çağrılır (bekletme süresi dolanlar sıraya girer). */
    fun tick() { scope.launch { if (!stopped) queue.tick() } }

    fun stop() { stopped = true }

    // ---- döngü içi ----

    private fun resetGate() {
        val fast = config.fastDetection
        gate = UnchangedRegionGate(fast)
        gateFast = fast
    }

    private suspend fun process(crop: LumaPlane, region: LiveRegion, cfg: LoopConfig, frameAt: Long, chroma: ChromaCrop? = null) {
        if (stopped) return
        if (gateFast != cfg.fastDetection) resetGate()
        val coarse = FrameTrace.coarse(crop)
        val lines = if (gate.shouldReuse(coarse)) lastLines else {
            ocrRuns++
            val read = try {
                withTimeoutOrNull(ocrTimeoutMs) { reader.read(crop) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                log("yazı tanıma hata verdi: ${e.message}")
                null
            }
            // Okunamayan ya da süresi dolan kare atlanır; bir sonraki okumada yeniden denenir.
            if (read == null) { gate.reset(); return }
            read.also { lastLines = it }
        }
        if (stopped) return
        readings++
        val now = clock.nowMs()
        val grid = FrameTrace.grid(crop)
        val drop = cfg.dropLine
        val kept = if (drop == null) lines else lines.filterNot { l -> runCatching { drop(l.text, l.box?.let(region::toFrame)) }.getOrDefault(false) }
        // Süzgeç her okumada çalışır (eskiyen satır saati harita açıkken de ilerler); bastırılınca sonuç atılır.
        val filtered = filter.filter(kept, region, now, cfg.taskLine)
        val base = if (cfg.subtitlesSuppressed) LiveReading.EMPTY else filtered
        // Ekrandaki satırın kenarında simge kırıntısıyla okunuşu (`OC Hold to …`) aynı altyazıdır.
        val onScreen = stabilizer.shownText
        val reading = if (onScreen != null && SubtitleIcons.sameIgnoringCrumbs(base.text, onScreen))
            LiveReading(base.lines.map { it.copy(text = SubtitleIcons.withoutEdgeCrumbs(it.text)) }) else base
        listener.onReading(lines, reading, region)
        queue.onReading(reading.text)
        when (val d = stabilizer.onReading(reading, now, grid)) {
            is LiveDecision.Translate -> {
                pending.put(LiveText.key(d.text), Pending(reading.box?.let(region::toFrame), frameAt))
                shot = shotOf(reading, region, crop, chroma)
                queue.submit(d.text, d.replacesPrevious)
            }
            is LiveDecision.Restore -> {
                pending.put(LiveText.key(d.text), Pending(reading.box?.let(region::toFrame), frameAt))
                shot = shotOf(reading, region, crop, chroma)
                if (!queue.restore(d.text)) queue.submit(d.text, false)
            }
            LiveDecision.Clear -> lastShownId?.let { id -> lastShownId = null; listener.onClear(id) }
            LiveDecision.Nothing -> Unit
        }
    }

    private fun shotOf(reading: LiveReading, region: LiveRegion, crop: LumaPlane, chroma: ChromaCrop?) =
        SubtitleIcons.Shot(reading.text, reading.lines.map { l -> l.copy(box = l.box?.let(region::toFrame)) }, IconPixels.of(crop, region, chroma))

    /**
     * Satırda tuş simgesi varsa (Mac `SubtitleSession`) satır `⟦T1⟧` yer tutucusuyla tek parça çevrilir; önbellek ve
     * havuz anahtarı yer tutuculu metindir. Sıranın ve sabitleyicinin metni okunan satır olarak kalır.
     */
    private suspend fun translateOne(text: String): LiveTranslation? {
        val started = clock.nowMs()
        val s = shot?.takeIf { LiveText.key(it.text) == LiveText.key(text) || LiveStabilizer.isSameSubtitle(text, it.text) }
        val prep = runCatching { SubtitleIcons.prepare(text, s) }.getOrNull()
        val asked = prep?.text ?: text
        val r = try { translate(asked) } catch (e: CancellationException) { throw e } catch (e: Exception) { null } ?: return null
        val out = if (prep == null) r else {
            placeholderSources.put(LiveText.key(asked), text)
            r.copy(source = text, text = SubtitleIcons.finish(r.text, prep, config.target.code))
        }
        results.put(LiveText.key(text), Done(out, clock.nowMs() - started, prep?.icons.orEmpty()))
        return LiveTranslation(out.text, fromPack = out.origin == LineResult.Origin.PACK)
    }

    private fun onQueueShow(show: LiveShow) {
        if (stopped) return
        val cfg = config
        var text = show.translation
        if (!cfg.showSpeakerNames) text = SpeakerPrefix.stripNames(show.source, text)
        text = cfg.target.forDisplay(text)
        val key = LiveText.key(show.source)
        val done = results.get(key)
        val p = pending.get(key)
        val id = ++nextId
        lastShownId = id
        val fresh = show.kind == LiveShowKind.NEW
        // Tuş simgeleri: yalnız metinde yer tutucusu kalanlar; telefon/geçmiş okunur biçimi (`[→]`) görür.
        val icons = SubtitleIcons.used(text, done?.icons.orEmpty())
        val readable = IconPlaceholders.readable(text, icons)
        listener.onShow(ShownLine(
            id = id,
            source = show.source,
            text = readable,
            durationMs = show.durationMs,
            replacesPrevious = show.replacesPrevious,
            kind = show.kind,
            fromPack = show.fromPack,
            origin = done?.result?.origin,
            engine = done?.result?.engine,
            box = p?.box,
            latencyMs = if (fresh && p != null) (clock.nowMs() - p.frameAt).coerceAtLeast(0) else null,
            translateMs = if (fresh && !show.fromPack) done?.ms else null,
            tvText = if (icons.isEmpty()) readable else text,
            icons = icons,
        ))
    }

    private fun onQueueFailed(text: String) {
        if (stopped) return
        stabilizer.onTranslationFailed(text, clock.nowMs())
        listener.onTranslationFailed(text)
    }

    /** Küçük LRU (yalnız döngü iş parçacığında). */
    private class Lru<K, V>(private val max: Int) {
        private val map = LinkedHashMap<K, V>()
        fun put(k: K, v: V) { map.remove(k); map[k] = v; while (map.size > max) map.remove(map.keys.first()) }
        fun get(k: K): V? = map[k]
    }

    companion object {
        const val MIN_READ_INTERVAL_MS = 200L
        const val OCR_TIMEOUT_MS = 5_000L

        /** Kare kutularının kırpmaya düşen kısmı siyaha boyanır. */
        fun paint(crop: LumaPlane, region: LiveRegion, boxes: List<LiveBox>) {
            for (b in boxes) {
                val x0 = (((b.left - region.left) / region.width) * crop.width).toInt().coerceIn(0, crop.width)
                val x1 = (((b.right - region.left) / region.width) * crop.width).toInt().coerceIn(0, crop.width)
                val y0 = (((b.top - region.top) / region.height) * crop.height).toInt().coerceIn(0, crop.height)
                val y1 = (((b.bottom - region.top) / region.height) * crop.height).toInt().coerceIn(0, crop.height)
                for (y in y0 until y1) java.util.Arrays.fill(crop.data, y * crop.rowStride + x0, y * crop.rowStride + x1, 0)
            }
        }

        /** Bölgenin yarım çözünürlüklü U ve V düzlemleri ([left] ve [top] çift). */
        fun copyChroma(c: ChromaPlanes, left: Int, top: Int, width: Int, height: Int): ChromaCrop {
            val cw = (width + 1) / 2; val ch = (height + 1) / 2
            val u = ByteArray(cw * ch); val v = ByteArray(cw * ch)
            val us = c.u.duplicate(); val vs = c.v.duplicate()
            for (y in 0 until ch) for (x in 0 until cw) {
                val i = (top / 2 + y) * c.rowStride + (left / 2 + x) * c.pixelStride
                u[y * cw + x] = if (i < us.limit()) us.get(i) else 128.toByte()
                v[y * cw + x] = if (i < vs.limit()) vs.get(i) else 128.toByte()
            }
            return ChromaCrop(u, v, cw, ch)
        }

        /** Bölgeyi satır satır kopyalar (satır aralığına uyar). */
        fun copyCrop(frame: VideoFrame, left: Int, top: Int, width: Int, height: Int): LumaPlane {
            val out = ByteArray(width * height)
            val src = frame.luma.duplicate()
            for (y in 0 until height) {
                src.position((top + y) * frame.stride + left)
                src.get(out, y * width, width)
            }
            return LumaPlane(out, width, height)
        }
    }
}
