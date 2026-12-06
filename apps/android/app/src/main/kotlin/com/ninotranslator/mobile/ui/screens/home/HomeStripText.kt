// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import androidx.annotation.StringRes
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.Engine

/**
 * Alt şeridin kısa etiketleri (Mac'teki `home.short.*` ve kısa durumlar). [key] strings.xml adıdır (testler bütün
 * dillerde var olduklarını ve kısa kaldıklarını sınar).
 */
enum class StripLabel(val key: String, @StringRes val res: Int) {
    CONNECTED("nino_connected", R.string.nino_connected),
    CONNECTING("home_connecting", R.string.home_connecting),
    NOT_CONNECTED("home_not_paired", R.string.home_not_paired),
    WAITING("nino_waiting", R.string.nino_waiting),
    RECONNECTING("home_drop_other", R.string.home_drop_other),
    NOT_FOUND("home_short_not_found", R.string.home_short_not_found),
    NO_REPLY("home_short_no_reply", R.string.home_short_no_reply),
    ASLEEP("home_short_asleep", R.string.home_short_asleep),
    BUSY("home_short_busy", R.string.home_short_busy),
    PAIR_AGAIN("home_short_pair_again", R.string.home_short_pair_again),
    PASSCODE("home_short_passcode", R.string.home_short_passcode),
    PASSCODE_WRONG("home_short_passcode_wrong", R.string.home_short_passcode_wrong),
    REMOTE_PLAY_OFF("home_short_remote_play_off", R.string.home_short_remote_play_off),
    NO_PICTURE("home_short_no_picture", R.string.home_short_no_picture),
    SESSION_REFUSED("home_short_session_refused", R.string.home_short_session_refused),
    NO_CARD("home_short_no_card", R.string.home_short_no_card),
    PERMISSION("home_short_permission", R.string.home_short_permission),
    DARK_SCREEN("home_short_dark_screen", R.string.home_short_dark_screen),
    TV_SET_UP("home_short_tv_set_up", R.string.home_short_tv_set_up),
}

/** Durum noktasının tonu (Mac `NinoStatusTone`): boşta gri, hazır mavi, bağlanırken mavi, sorun turuncu, akarken yeşil. */
enum class StripTone { IDLE, READY, BUSY, WARNING, GOOD }

/** Görüntü kaynağı öğesinin değeri: kısa etiket ya da "<ad> · hazır". */
sealed interface SourceValue {
    data class Label(val label: StripLabel) : SourceValue
    data class Ready(val name: String) : SourceValue
}

/** Çeviri bağlantısının değeri (Mac §6.2). */
sealed interface TranslationValue {
    /** "Nino · <oyun> Aktif". */
    data class PoolGame(val game: String) : TranslationValue
    /** Kullanıcının kendi motoru (marka adı, çevrilmez). */
    data class EngineName(val name: String) : TranslationValue
    /** Yalnız "Nino". */
    data object Nino : TranslationValue
}

/** Fiş balonunun metni (Mac `LivingRoomScene.hintKey`). */
enum class PlugHintText(@StringRes val res: Int) {
    UNPLUG_TO_STOP(R.string.home_unplug_to_stop),
    PLUG_IN_TO_START(R.string.home_plug_in_to_start),
    CONNECT_XBOX_FIRST(R.string.home_hint_connect_xbox_first),
    CONNECT_PS5_FIRST(R.string.home_hint_connect_ps5_first),
}

/** Ortadaki güncelleme durumu (Mac `UpdateCenter`), ilk uyan. */
sealed interface UpdateCenterState {
    data class Downloading(val version: String) : UpdateCenterState
    data class NewVersion(val version: String) : UpdateCenterState
    data object TvNew : UpdateCenterState
    data object Checking : UpdateCenterState
    data object UpToDate : UpdateCenterState
    data object AllUpToDate : UpdateCenterState
    data object Check : UpdateCenterState
}

/** Alt şeridin ve fiş balonunun saf kuralları (Mac `HomeStatus`, `UpdateCenter`). */
object HomeStripText {
    /**
     * Hizmetin neden anahtarından kısa etiket. Her PS5 nedeni, kart sorunu ve Xbox nedeni bir etikete düşer;
     * bilinmeyen anahtar "Yeniden bağlanılıyor…" olur.
     */
    fun reasonLabel(key: String?): StripLabel = when (key) {
        null -> StripLabel.CONNECTING
        "phase_asleep" -> StripLabel.ASLEEP
        "phase_in_use", "xbox_phase_busy" -> StripLabel.BUSY
        "phase_refused", "phase_registration_invalid", "xbox_error_sign_in", "xbox_error_no_account" -> StripLabel.PAIR_AGAIN
        "phase_passcode" -> StripLabel.PASSCODE
        "phase_passcode_incorrect" -> StripLabel.PASSCODE_WRONG
        "phase_remote_play_disabled" -> StripLabel.REMOTE_PLAY_OFF
        "phase_no_picture" -> StripLabel.NO_PICTURE
        "phase_not_found", "phase_not_found_host" -> StripLabel.NOT_FOUND
        "phase_network", "xbox_phase_network", "xbox_phase_unreachable", "xbox_phase_timeout" -> StripLabel.NO_REPLY
        "phase_rejected", "phase_rejected_code", "xbox_phase_service", "xbox_phase_start_failed", "xbox_error_webrtc",
        "xbox_error_unexpected" -> StripLabel.SESSION_REFUSED
        "phase_connecting", "xbox_phase_connecting", "capture_phase_opening", "phase_preparing" -> StripLabel.CONNECTING
        "capture_not_found" -> StripLabel.NO_CARD
        "capture_no_permission" -> StripLabel.PERMISSION
        "capture_black" -> StripLabel.DARK_SCREEN
        else -> StripLabel.RECONNECTING
    }

    /**
     * Görüntü kaynağının kısa değeri. Kapalıyken eşli konsolda "<ad> · hazır" (ad yoksa konsolun adı); kartta
     * "Bekleniyor"; eşli değilse "Bağlı değil". Açıkken akıyorsa "Bağlı", değilse nedenin kısa etiketi.
     */
    fun sourceValue(
        running: Boolean,
        streaming: Boolean,
        paired: Boolean,
        captureCard: Boolean,
        name: String?,
        consoleLabel: String,
        problemKey: String?,
    ): SourceValue = when {
        running && streaming -> SourceValue.Label(StripLabel.CONNECTED)
        running -> SourceValue.Label(reasonLabel(problemKey))
        captureCard -> SourceValue.Label(StripLabel.WAITING)
        paired -> SourceValue.Ready(name?.takeIf { it.isNotBlank() } ?: consoleLabel)
        else -> SourceValue.Label(StripLabel.NOT_CONNECTED)
    }

    fun sourceTone(running: Boolean, streaming: Boolean, paired: Boolean, problemKey: String?): StripTone = when {
        running && streaming -> StripTone.GOOD
        running && problemKey != null && reasonLabel(problemKey) != StripLabel.CONNECTING -> StripTone.WARNING
        running -> StripTone.BUSY
        paired -> StripTone.READY
        else -> StripTone.IDLE
    }

    /** TV öğesi: kurulu değilse "Bağlayın ›"; kuruluysa bağlı TV varsa "Bağlı", yoksa "Bekleniyor". */
    fun tvLabel(tvSetUp: Boolean, connectedTvs: Int): StripLabel = when {
        !tvSetUp && connectedTvs == 0 -> StripLabel.TV_SET_UP
        connectedTvs > 0 -> StripLabel.CONNECTED
        else -> StripLabel.WAITING
    }

    fun tvTone(tvSetUp: Boolean, running: Boolean, connectedTvs: Int): StripTone = when {
        !tvSetUp && connectedTvs == 0 -> StripTone.WARNING
        connectedTvs > 0 -> if (running) StripTone.GOOD else StripTone.READY
        running -> StripTone.BUSY
        else -> StripTone.READY
    }

    /**
     * Çeviri bağlantısı, ilk uyan: havuz öncelikli oyun (hedef Türkçe), kullanıcının kendi motoru, tanınan oyun,
     * yalnız "Nino". Hiçbir dilde "ücretsiz" yazılmaz.
     */
    fun translationValue(game: String?, poolFirst: Boolean, targetLanguage: String, engine: Engine): TranslationValue {
        val name = gameLabel(game)
        if (name != null && poolFirst && targetLanguage == "tr") return TranslationValue.PoolGame(name)
        engineName(engine)?.let { return TranslationValue.EngineName(it) }
        if (name != null) return TranslationValue.PoolGame(name)
        return TranslationValue.Nino
    }

    /**
     * Oyunun şeritteki adı: kimlik gelirse ("pool-grand-theft-auto-vi", "gta-6") okunur ad ("GTA 6"); başlık gelirse
     * ("Elden Ring") olduğu gibi. Kimlik hiç görünmez (4.5.4 kullanıcı fotoğrafı).
     */
    fun gameLabel(game: String?): String? {
        val g = game?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        val looksLikeId = g.none { it.isWhitespace() || it.isUpperCase() } && g.any { it == '-' || it == '_' }
        if (!looksLikeId) return g
        return com.ninotranslator.core.packs.GameIds.name(com.ninotranslator.core.packs.GameIds.ofPack(g)).ifEmpty { g }
    }

    /** Kullanıcının kendi motorunun adı; Nino'nun kendi çevirisinde null. */
    fun engineName(engine: Engine): String? = when (engine) {
        Engine.FREE -> null
        Engine.DEEPL -> "DeepL"
        Engine.GOOGLE -> "Google Translate"
        Engine.GEMINI -> "Gemini"
        Engine.OPENAI -> "ChatGPT"
        Engine.CLAUDE -> "Claude"
    }

    /**
     * Fiş balonu, ilk uyan: açıkken çıkarmaya, başlatılabiliyorken takmaya çağırır; başlatılamıyorsa önce ne
     * bağlanacağını söyler. Android'de Xbox'ı başlatan Xbox ve Microsoft girişidir (Mac'te TV), metin ona göre.
     */
    fun plugHint(running: Boolean, canStart: Boolean, xbox: Boolean): PlugHintText = when {
        running -> PlugHintText.UNPLUG_TO_STOP
        canStart -> PlugHintText.PLUG_IN_TO_START
        xbox -> PlugHintText.CONNECT_XBOX_FIRST
        else -> PlugHintText.CONNECT_PS5_FIRST
    }

    /**
     * Ortadaki güncelleme durumu. [downloading] uygulama içi indirme sürüyor; [newVersion] yeni sürüm biliniyor;
     * [tvOutdated] TV'deki Nino eski; [checked] bu açılışta en az bir denetim yapıldı (ya da son duyuru biliniyor);
     * [tvCurrent] bağlı TV güncel.
     */
    fun updateCenter(
        downloading: Boolean,
        newVersion: String?,
        tvOutdated: Boolean,
        checking: Boolean,
        checked: Boolean,
        tvCurrent: Boolean,
    ): UpdateCenterState = when {
        newVersion != null && downloading -> UpdateCenterState.Downloading(newVersion)
        newVersion != null -> UpdateCenterState.NewVersion(newVersion)
        tvOutdated -> UpdateCenterState.TvNew
        checking -> UpdateCenterState.Checking
        checked && tvCurrent -> UpdateCenterState.AllUpToDate
        checked -> UpdateCenterState.UpToDate
        else -> UpdateCenterState.Check
    }

    /** Sürüm hapı: tam sürüm, "V" önekiyle ("4.5.4" → "V4.5.4"); "-beta" gibi ekler atılır. */
    fun shortVersion(versionName: String): String {
        val core = versionName.substringBefore('-').trim()
        return "V" + core.ifEmpty { versionName }
    }
}

/**
 * Fiş balonunun görünürlüğü (Mac `PlugHintVisibility`). Saf: saat ms olarak dışarıdan verilir.
 * - Fiş hiç kullanılmadıysa balon hep görünür.
 * - Sonra normalde soluktur; parmak prizde, fişte ya da balondayken görünür, kalkınca 1 sn daha görünür kalır.
 * - Fiş takılıp çıkarılınca (dokunma, sürükleme) 2 sn görünür.
 */
class PlugHintVisibility(learned: Boolean) {
    var learned: Boolean = learned; private set
    var touching: Boolean = false; private set
    var visibleUntilMs: Long? = null; private set

    fun touchChanged(inside: Boolean, nowMs: Long) {
        if (inside == touching) return
        touching = inside
        if (!inside) extend(nowMs + HOVER_LINGER_MS)
    }

    fun plugUsed(nowMs: Long) {
        learned = true
        extend(nowMs + USE_FLASH_MS)
    }

    fun isVisible(nowMs: Long): Boolean {
        if (!learned || touching) return true
        val until = visibleUntilMs ?: return false
        return nowMs < until
    }

    /** Görünürlüğün kendiliğinden değişeceği an; yoksa null. */
    fun nextChange(afterMs: Long): Long? {
        if (!learned || touching) return null
        val until = visibleUntilMs ?: return null
        return until.takeIf { it > afterMs }
    }

    private fun extend(toMs: Long) {
        val until = visibleUntilMs
        if (until != null && until > toMs) return
        visibleUntilMs = toMs
    }

    companion object {
        /** Soluk hâlin opaklığı (Mac ile aynı, neredeyse görünmez). */
        const val FADED_ALPHA = 0.06f
        const val HOVER_LINGER_MS = 1_000L
        const val USE_FLASH_MS = 2_000L
        const val FADE_IN_MS = 200
        const val FADE_OUT_MS = 500
        /** Kalıcı bayrağın yeri: ayarlardan ayrı küçük dosya. */
        const val PREFS = "nino_home_ui"
        const val LEARNED_KEY = "ninoPlugHintLearned"
    }
}
