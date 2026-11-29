// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.service

import com.ninotranslator.core.link.DisplayHub
import com.ninotranslator.core.link.ShowPayload
import com.ninotranslator.core.link.SubtitlePosition
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.launch

/** TV'ye gönderim. Gerçeği [HubTvOutput] (DisplayHub); testlerde sahtesi. */
interface TvOutput {
    val connectedCount: StateFlow<Int>
    /** Açılamayan portlar (altyazı sunucusu). */
    val portProblems: StateFlow<Set<Int>>
    /** false iken altyazı olayları TV'ye gitmez (hedef "bu telefon"); style/started/stopped yine gider. */
    var subtitlesToTv: Boolean
    fun start()
    fun close()
    suspend fun show(payload: ShowPayload)
    suspend fun clear(id: Int)
    fun setStyle(style: Map<String, Any?>)
    suspend fun started()
    suspend fun stopped()
    /** "Ekranı çevir" ve yan çeviriler (tv.md `screen`). [overlay] true ise TV altyazıyı silmez. */
    suspend fun screen(items: List<Map<String, Any?>>, durationMs: Int, overlay: Boolean) {}
    suspend fun screenClear() {}
    /** Ek alan kutusu; [text] boşsa kutu kalkar (tv.md `region`). */
    suspend fun region(id: String, text: String, box: Map<String, Double>?, lineHeight: Double?) {}
    suspend fun regionClearAll() {}
}

/** DisplayHub üstünde TV çıkışı. */
class HubTvOutput(private val hub: DisplayHub, scope: CoroutineScope) : TvOutput {
    override val connectedCount: StateFlow<Int> = hub.displays.map { it.size }.stateIn(scope, SharingStarted.Eagerly, 0)
    override val portProblems: StateFlow<Set<Int>> get() = hub.portProblems
    override var subtitlesToTv: Boolean
        get() = hub.tvSubtitlesEnabled
        set(v) { hub.tvSubtitlesEnabled = v }
    override fun start() = hub.start()
    override fun close() = hub.close()
    override suspend fun show(payload: ShowPayload) = hub.show(payload)
    override suspend fun clear(id: Int) = hub.clear(id)
    override fun setStyle(style: Map<String, Any?>) = hub.setStyle(style)
    override suspend fun started() = hub.started()
    override suspend fun stopped() = hub.stopped()
    override suspend fun screen(items: List<Map<String, Any?>>, durationMs: Int, overlay: Boolean) = hub.screen(items, durationMs, overlay)
    override suspend fun screenClear() = hub.screenClear()
    override suspend fun region(id: String, text: String, box: Map<String, Double>?, lineHeight: Double?) = hub.region(id, text, box, lineHeight)
    override suspend fun regionClearAll() = hub.regionClearAll()
}

/** TV'siz çıkış (testler ve TV katmanı yokken). */
class NoTvOutput : TvOutput {
    override val connectedCount = MutableStateFlow(0)
    override val portProblems = MutableStateFlow<Set<Int>>(emptySet())
    override var subtitlesToTv = true
    override fun start() {}
    override fun close() {}
    override suspend fun show(payload: ShowPayload) {}
    override suspend fun clear(id: Int) {}
    override fun setStyle(style: Map<String, Any?>) {}
    override suspend fun started() {}
    override suspend fun stopped() {}
}

/**
 * Gösterilen satırı TV'ye (hedef TV ise) ve telefon ekranına dağıtır (servis.md 3.3–3.4, tv.md 1.5).
 * Telefon ekranının durumu [phone]'dadır; [onPhone] her değişiklikte çağrılır.
 */
class SubtitleRouter(
    private val scope: CoroutineScope,
    private val tv: TvOutput,
    private val wallClock: () -> Long,
    private val monoClock: () -> Long,
    /** Altyazının yeri (Mac: bölge üstteyse `top`; [TvShow.position]). */
    private val position: () -> SubtitlePosition = { SubtitlePosition.BOTTOM },
    /** "Konuşanın adı" ayarı: kapalıysa `speaker` gitmez. */
    private val showSpeakerNames: () -> Boolean = { true },
    /** Buzlu zemin (`show.cover`): kutunun arkasının base64 JPEG'i ([FrostShots.cover]); yoksa null. */
    private val cover: (com.ninotranslator.core.reading.live.LiveBox) -> String? = { null },
    private val onPhone: (PhoneLines.State, Int) -> Unit,
) {
    val phone = PhoneLines()
    private var phoneId = 0

    /** Okunan bölgenin aydınlığı 0–1 (`show.light`); kare geldikçe [SceneLight] ile güncellenir. */
    @Volatile var light: Double? = null

    fun show(line: ShownLine) {
        // Mac: her gösterilen satırda, kutusu biliniyorsa son kareden (TV'ye altyazı gitmiyorsa hesaplanmaz).
        val c = line.box?.takeIf { tv.subtitlesToTv }?.let { b -> runCatching { cover(b) }.getOrNull() }
        val payload = TvShow.payload(line, position(), showSpeakerNames(), light, c)
        scope.launch { runCatching { tv.show(payload) } }
        // Telefon ekranı adı metinde görür (sarı çizer).
        val st = phone.show(line.source, line.text, line.replacesPrevious, line.durationMs, monoClock())
        onPhone(st, ++phoneId)
    }

    fun clear(id: Int) {
        scope.launch { runCatching { tv.clear(id) } }
        onPhone(phone.clear(), ++phoneId)
    }

    /** Düzenli çağrılır: telefondaki satırın süresi doldu mu. */
    fun tick() { phone.expire(monoClock())?.let { onPhone(it, ++phoneId) } }
}

/**
 * TV'ye giden `show` (Mac `SubtitleSession.show` ile alan alan aynı): `text` konuşan adı olmadan, ad ayrı `speaker`;
 * `box`, `paragraphs` (adsız metinde satır sonu varsa), `replace`, `light`, `cover` (buzlu zemin), `icons` (yalnız metinde kalan yer
 * tutucular). `at` yalnız eski 8787 olayında vardır (LegacyEventServer koyar).
 */
object TvShow {
    private const val RLM = '\u200F'

    /** Mac kuralı: hazır bölge "üst" ya da bölgenin altı ekranın yarısından yukarıdaysa `top`. */
    fun position(preset: com.ninotranslator.mobile.data.AreaPreset, regionBottom: Double): SubtitlePosition =
        if (preset == com.ninotranslator.mobile.data.AreaPreset.TOP || regionBottom < 0.5) SubtitlePosition.TOP else SubtitlePosition.BOTTOM

    fun payload(line: ShownLine, position: SubtitlePosition, showSpeakerNames: Boolean, light: Double?, cover: String? = null): ShowPayload {
        val (text, speaker) = splitSpeaker(line.tvText, line.source, showSpeakerNames)
        val used = com.ninotranslator.core.link.IconPlaceholders.ids(text).toSet()
        val icons = line.icons.filter { it.id in used }
        val extras = LinkedHashMap<String, Any?>()
        line.box?.let { b -> extras["box"] = mapOf("left" to b.left, "top" to b.top, "right" to b.right, "bottom" to b.bottom) }
        if ('\n' in text) extras["paragraphs"] = true
        if (line.replacesPrevious) extras["replace"] = true
        light?.let { extras["light"] = it }
        cover?.let { extras["cover"] = it }
        speaker?.let { extras["speaker"] = it }
        com.ninotranslator.core.link.LinkIcon.encode(icons)?.let { extras["icons"] = it }
        return ShowPayload(
            id = line.id, text = text, source = line.source, position = position,
            durationMs = line.durationMs.toInt(), extras = extras,
        )
    }

    /**
     * Mac `SubtitleSession.splitSpeaker`: yalnız kaynakta tek bir baştaki etiket (`AD: …`) varsa ve çeviri o adla
     * başlıyorsa ad ayrılır; çok konuşanlı satırda adlar metinde kalır. Ayar kapalıysa ad hiç gönderilmez.
     * Sağdan sola işareti (U+200F) baştaysa gövdenin başında korunur.
     */
    fun splitSpeaker(text: String, source: String?, showSpeakerNames: Boolean): Pair<String, String?> {
        val lines = (source ?: "").split('\n').map { it.trim() }.filter { it.isNotEmpty() }
        if (!showSpeakerNames) return text to null
        val name = lines.firstOrNull()?.let { com.ninotranslator.core.reading.live.SpeakerPrefix.parse(it)?.name } ?: return text to null
        if (lines.count { com.ninotranslator.core.reading.live.SpeakerPrefix.parse(it) != null } != 1) return text to null
        val mark = text.startsWith(RLM)
        val t = if (mark) text.substring(1) else text
        for (sep in listOf(":", "：")) {
            if (!t.startsWith(name + sep)) continue
            val body = t.substring(name.length + sep.length).trim()
            return if (body.any { it.isLetter() }) (if (mark) "$RLM$body" else body) to name else text to null
        }
        return text to null
    }
}
