// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import java.util.Locale

/**
 * Oyun odası tabelasının kuralları (saf; Android'e bağlı değil). Ana ekranda TV'nin üstünde neon yazı:
 * Latin adlarda "{AD}'S GAMING ROOM", Arapça harfli adlarda "غرفة ألعاب {AD}".
 */
object RoomSign {
    /** Oda adının en çok karakter sayısı (Unicode kod noktası). */
    const val MAX_NAME = 16

    /** Arapça konuşulan bölgeler (ad yalnız bunlarda ve Türkiye'de sorulur). */
    private val ARABIC_REGIONS = setOf(
        "SA", "AE", "EG", "QA", "KW", "BH", "OM", "JO", "LB", "SY", "IQ", "YE", "PS", "LY", "TN", "DZ", "MA", "SD", "MR",
    )

    /** Ad sorulur mu: bölge Türkiye ya da Arapça bölge, veya arayüz/cihaz dili Arapça. */
    fun eligible(region: String?, uiLanguage: String?, deviceLanguage: String?): Boolean {
        val r = region.orEmpty().uppercase(Locale.ROOT)
        return r == "TR" || r in ARABIC_REGIONS || lang(uiLanguage) == "ar" || lang(deviceLanguage) == "ar"
    }

    /** İlk açılışta (kurulum ya da bu sürüme güncelleme sonrası) bir kez sorulur. */
    fun shouldAsk(asked: Boolean, eligible: Boolean): Boolean = !asked && eligible

    private fun lang(tag: String?) = tag.orEmpty().substringBefore('-').substringBefore('_').lowercase(Locale.ROOT)

    /** Ad temizliği: kenar boşlukları ve satır sonları atılır, ara boşluklar teke iner, en çok [MAX_NAME] karakter. */
    fun clean(raw: String?): String {
        val oneLine = raw.orEmpty().replace(Regex("\\s+"), " ").trim()
        val count = oneLine.codePointCount(0, oneLine.length)
        if (count <= MAX_NAME) return oneLine
        return oneLine.substring(0, oneLine.offsetByCodePoints(0, MAX_NAME)).trimEnd()
    }

    /** Yazarken alanın sınırı: boşluklar korunur, yalnız uzunluk kesilir. */
    fun limit(raw: String): String {
        val noBreaks = raw.replace('\n', ' ')
        val count = noBreaks.codePointCount(0, noBreaks.length)
        return if (count <= MAX_NAME) noBreaks else noBreaks.substring(0, noBreaks.offsetByCodePoints(0, MAX_NAME))
    }

    /** Adda Arapça harf var mı (Arapça, Arapça ek blokları ve sunum biçimleri). */
    fun isArabic(name: String): Boolean = name.codePoints().anyMatch { c ->
        c in 0x0600..0x06FF || c in 0x0750..0x077F || c in 0x08A0..0x08FF || c in 0xFB50..0xFDFF || c in 0xFE70..0xFEFF
    }

    /**
     * Tabela yazısı; ad boşsa null. Latin biçim her dilde İngilizce kalıptır ve tamamı büyük harftir; büyütme
     * [uppercaseLocale] ile yapılır (Türkçede "i" → "İ"). Kesme işaretinden sonra her zaman "S" gelir.
     */
    fun text(name: String?, uppercaseLocale: Locale = Locale.ROOT): String? {
        val n = clean(name)
        if (n.isEmpty()) return null
        return if (isArabic(n)) "غرفة ألعاب $n" else "${n.uppercase(uppercaseLocale)}'S GAMING ROOM"
    }

    /** Büyük harf yerel ayarı: Türkçe arayüzde ya da Türkiye bölgesinde Türkçe kuralları. */
    fun uppercaseLocale(uiLanguage: String?, region: String?): Locale =
        if (lang(uiLanguage) == "tr" || region.equals("TR", ignoreCase = true)) Locale.forLanguageTag("tr") else Locale.ROOT

    /** Cihaz adı sadece marka/model olduğunda öneri verilmez. */
    private val GENERIC = setOf(
        "android", "phone", "tablet", "galaxy", "samsung", "pixel", "google", "xiaomi", "redmi", "poco", "mi", "oneplus",
        "huawei", "honor", "oppo", "vivo", "realme", "motorola", "moto", "nokia", "sony", "xperia", "lg", "lenovo", "asus",
        "zenfone", "rog", "nothing", "tecno", "infinix", "itel", "zte", "nubia", "meizu", "tcl", "alcatel", "general",
        "reeder", "casper", "my", "ipad", "iphone", "tab", "note",
    )

    /**
     * Önerilen ad: cihaz adının ilk sözcüğü ("Yunus's Galaxy" → "Yunus", "Ahmet’in telefonu" → "Ahmet"). Marka ya da
     * model adıysa, rakam içeriyorsa ya da [model] ile başlıyorsa boş.
     */
    fun suggestion(deviceName: String?, model: String? = null): String {
        val name = deviceName.orEmpty().trim()
        if (name.isEmpty()) return ""
        if (!model.isNullOrBlank() && name.startsWith(model.trim(), ignoreCase = true)) return ""
        val first = name.split(Regex("\\s+")).first()
        val bare = first.replace(Regex("(?i)['’](s|in|ın|un|ün|nin|nın|nun|nün)?$"), "").trim('-', '_', '.', ',')
        if (bare.isEmpty() || bare.any { it.isDigit() }) return ""
        if (bare.lowercase(Locale.ROOT) in GENERIC) return ""
        return clean(bare)
    }
}
