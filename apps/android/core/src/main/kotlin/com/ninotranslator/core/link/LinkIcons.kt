// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.link

import java.util.Locale

/**
 * Metindeki `⟦T1⟧` yer tutucusunun yerine çizilecek kumanda tuşu simgesi (NinoCore protokol.md "Tuş simgeleri").
 * [name] bilinen bir PS5 tuşudur (TV temiz vektör çizer); bilinmeyen simge [png] (base64, oyundan kesilmiş) olarak
 * gider. İkisi de varsa TV [name]'i kullanır.
 */
data class LinkIcon(val id: String, val name: String? = null, val png: String? = null) {
    /** Kurala uyan simge mi (kimlik, ad ya da görüntü, boylar)? */
    val isValid: Boolean get() {
        if (!isValidId(id)) return false
        if (!name.isNullOrEmpty() && name.length <= MAX_NAME_LENGTH) return true
        return !png.isNullOrEmpty() && png.length <= MAX_PNG_LENGTH
    }

    fun toMap(): Map<String, Any?> {
        val o = linkedMapOf<String, Any?>("id" to id)
        if (!name.isNullOrEmpty() && name.length <= MAX_NAME_LENGTH) o["name"] = name
        if (!png.isNullOrEmpty() && png.length <= MAX_PNG_LENGTH) o["png"] = png
        return o
    }

    /** Eski göstericiler için okunur karşılık (`[→]`, `[✕]`, `[L2]`); görüntülü simgede `[■]`. */
    val readable: String get() {
        val symbol = when (val n = name?.lowercase()) {
            "cross" -> "✕"; "circle" -> "○"; "square" -> "□"; "triangle" -> "△"
            "dpad-up" -> "↑"; "dpad-down" -> "↓"; "dpad-left" -> "←"; "dpad-right" -> "→"; "dpad" -> "✜"
            "options" -> "OPTIONS"; "create" -> "CREATE"; "touchpad" -> "TOUCHPAD"
            null -> "■"
            else -> n.uppercase()
        }
        return "[$symbol]"
    }

    companion object {
        /** Bir mesajdaki en çok simge. */
        const val MAX_COUNT = 8
        const val MAX_NAME_LENGTH = 24
        const val MAX_PNG_LENGTH = 200_000

        /** TV'nin (tv-web `text.js` NAMED) vektörle çizdiği adlar. */
        val KNOWN_NAMES = listOf(
            "cross", "circle", "square", "triangle", "dpad-up", "dpad-down", "dpad-left", "dpad-right", "dpad",
            "L1", "L2", "L3", "R1", "R2", "R3", "options", "create", "touchpad",
        )

        private val ID = Regex("^T\\d{1,2}$")
        fun isValidId(id: String) = ID.matches(id)

        /** JSON'a yazılacak liste: geçersizler atılır, en çok 8; boşsa null (alan hiç yazılmaz). */
        fun encode(icons: List<LinkIcon>?): List<Map<String, Any?>>? =
            icons.orEmpty().filter { it.isValid }.take(MAX_COUNT).map { it.toMap() }.ifEmpty { null }

        fun decode(json: Any?): List<LinkIcon>? = (json as? List<*>)?.mapNotNull { o ->
            val m = o as? Map<*, *> ?: return@mapNotNull null
            val id = m["id"] as? String ?: return@mapNotNull null
            LinkIcon(id, (m["name"] as? String)?.ifEmpty { null }, (m["png"] as? String)?.ifEmpty { null }).takeIf { it.isValid }
        }?.take(MAX_COUNT)?.ifEmpty { null }
    }
}

/**
 * `⟦T1⟧` yer tutucuları: çeviride korunur (terim yer tutucusu `⟦0⟧` yalnız rakamdır, çakışmaz), kaybolursa yerine konur,
 * eski göstericide okunur metne döner.
 */
object IconPlaceholders {
    val PATTERN = Regex("⟦T\\d{1,2}⟧")
    /** Çevirmenin bozduğu biçimler: `[T1]`, `⟦ T1 ⟧`, `【T1】`. */
    private val MANGLED = Regex("[⟦\\[【〚]\\s*[Tt]\\s*(\\d{1,2})\\s*[⟧\\]】〛]")

    fun tag(id: String) = "⟦$id⟧"

    fun ids(text: String): List<String> = PATTERN.findAll(text).map { it.value.drop(1).dropLast(1) }.toList()

    fun contains(text: String) = PATTERN.containsMatchIn(text)

    /** Yer tutucuları okunur metne çevirir (`[→]`); simgesi olmayan yer tutucu atılır. Eski 8787 yolu. */
    fun readable(text: String, icons: List<LinkIcon>?): String {
        if (!contains(text)) return text
        var out = PATTERN.replace(text) { m -> icons?.firstOrNull { it.id == m.value.drop(1).dropLast(1) }?.readable ?: "" }
        while ("  " in out) out = out.replace("  ", " ")
        return out.trim()
    }

    /** Eski gösterici için öğe: metin okunur biçimde, `icons` alanı yok. */
    fun legacyItem(item: Map<String, Any?>): Map<String, Any?> {
        if ("icons" !in item) return item
        val icons = LinkIcon.decode(item["icons"])
        val out = LinkedHashMap(item)
        out.remove("icons")
        (item["text"] as? String)?.let { out["text"] = readable(it, icons) }
        return out
    }

    private val TR_BUTTON = setOf(
        "tuş", "tuşu", "tuşunu", "tuşuna", "tuşa", "tuşla", "tuşuyla", "düğme", "düğmeyi", "düğmesini", "düğmeye",
        "düğmesine", "düğmeyle",
    )
    private val TR_VERBS = listOf("bas", "tıkla", "dokun", "çek", "kaydır", "çevir", "kullan")
    private val OTHER_BUTTON = setOf(
        "button", "key", "taste", "touche", "bouton", "botón", "boton", "tecla", "tasto", "pulsante", "botão", "knop",
        "przycisk", "кнопку", "кнопка", "клавишу", "زر", "الزر",
    )

    private fun isPunct(c: Char) = when (Character.getType(c).toByte()) {
        Character.CONNECTOR_PUNCTUATION, Character.DASH_PUNCTUATION, Character.START_PUNCTUATION, Character.END_PUNCTUATION,
        Character.INITIAL_QUOTE_PUNCTUATION, Character.FINAL_QUOTE_PUNCTUATION, Character.OTHER_PUNCTUATION -> true
        else -> false
    }

    /**
     * Çeviride kaybolan yer tutucuları yerine koyar (NinoCore `IconPlaceholders.ensure`). Önce çevirmenin bozduğu
     * biçimler (`[T1]`) düzeltilir. Türkçede: tuşu anlatan genel sözcüğün (`tuşu`) yerine, yoksa ilk fiilin (`basılı
     * tut`, `bas`) önüne, o da yoksa satır sonuna. Başka dillerde: genel sözcüğün yerine, yoksa satır başına.
     */
    fun ensure(translation: String, ids: List<String>, language: String): String {
        if (ids.isEmpty()) return translation
        var text = MANGLED.replace(translation) { m -> "⟦T${m.groupValues[1]}⟧" }
        // Kaynakta olmayan kimlik (çevirmen uydurdu) atılır; iki kez geçen yalnız ilk yerinde kalır.
        for (id in ids(text).distinct()) {
            if (id !in ids) { text = text.replace(tag(id), ""); continue }
            val first = text.indexOf(tag(id))
            text = text.substring(0, first + tag(id).length) + text.substring(first + tag(id).length).replace(tag(id), "")
        }
        val missing = ids.filter { tag(it) !in text }
        if (missing.isEmpty()) return text.replace(Regex(" {2,}"), " ").trim()
        val tr = language.lowercase().startsWith("tr")
        val locale = Locale.forLanguageTag(if (tr) "tr-TR" else "en-US")
        val words = text.split(' ').filter { it.isNotEmpty() }.toMutableList()
        fun core(w: String) = w.lowercase(locale).trim { isPunct(it) }
        for (id in missing) {
            val t = tag(id)
            val generic = if (tr) TR_BUTTON else OTHER_BUTTON
            val i = words.indexOfFirst { core(it) in generic }
            if (i >= 0) {
                val tail = words[i].takeLastWhile { isPunct(it) }
                words[i] = t + tail
                continue
            }
            if (tr) {
                val v = words.indexOfFirst { w -> val c = core(w); TR_VERBS.any { c.startsWith(it) } && !c.startsWith("basit") && !c.startsWith("çeki") }
                if (v >= 0) words.add(v, t)
                else if (words.isNotEmpty()) {
                    val w = words.last()
                    val tail = w.takeLastWhile { isPunct(it) }
                    words[words.lastIndex] = w.dropLast(tail.length) + " " + t + tail
                } else words += t
            } else words.add(0, t)
        }
        return words.joinToString(" ")
    }
}
