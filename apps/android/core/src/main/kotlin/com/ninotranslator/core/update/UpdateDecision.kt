// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.update

/** Güncelleme nasıl yapılır: Play Store sayfası ya da uygulama içinde inen APK. */
enum class UpdateChannel { PLAY_STORE, APK }

/** Kartın vurgusu. Hiçbiri uygulamayı kilitlemez. */
enum class UpdateLevel { AVAILABLE, IMPORTANT }

/** Ana ekran kartının verisi. */
data class AppUpdateOffer(
    val version: String,
    val level: UpdateLevel,
    val channel: UpdateChannel,
    val sizeBytes: Long?,
    val notes: String?,
    val url: String?,
)

/**
 * Telefon güncellemesinin saf kuralları. Ağ yoksa son bilinen değerle karar verilir; hiç değer yoksa kart çıkmaz.
 * Kart kapatılırsa o açılış boyunca gizli kalır, sonraki açılışta yeniden çıkar.
 */
object UpdateDecision {
    const val PLAY_INSTALLER = "com.android.vending"

    /**
     * Kanal: Play derlemesi ([apkAllowed] false) her zaman Play sayfasını açar; APK derlemesi Play'den kurulmuşsa da
     * Play akışı kullanılır (Play kopyasının üstüne APK kurulamaz).
     */
    fun channel(apkAllowed: Boolean, installer: String?): UpdateChannel =
        if (!apkAllowed || installer == PLAY_INSTALLER) UpdateChannel.PLAY_STORE else UpdateChannel.APK

    /**
     * [release]: son bilinen sunucu duyurusu (yoksa null). [githubLatest]: GitHub'daki son yayın (yalnız APK kanalında
     * sayılır; Play'de o sürüm mağazaya henüz gelmemiş olabilir). [dismissed]: bu açılışta kart kapatıldı mı.
     */
    fun offer(
        current: String,
        release: AppRelease?,
        githubLatest: String?,
        channel: UpdateChannel,
        dismissed: Boolean,
        language: String,
    ): AppUpdateOffer? {
        if (dismissed) return null
        val candidates = listOfNotNull(release?.latest, githubLatest?.takeIf { channel == UpdateChannel.APK }, release?.min)
        val target = candidates.maxWithOrNull { a, b -> Versions.compare(a, b) } ?: return null
        if (!Versions.isNewer(target, current)) return null
        val important = release?.min?.let { Versions.isNewer(it, current) } == true
        // Boyut ve notlar yalnız duyurulan sürüm hedefse doğru; GitHub daha yeniyse bilinmez.
        val announced = release?.latest?.let { Versions.compare(it, target) == 0 } == true ||
            (release?.latest == null && release?.min?.let { Versions.compare(it, target) == 0 } == true)
        return AppUpdateOffer(
            version = target,
            level = if (important) UpdateLevel.IMPORTANT else UpdateLevel.AVAILABLE,
            channel = channel,
            sizeBytes = release?.size?.takeIf { announced },
            notes = if (announced) UpdateNotes.pick(release?.notes.orEmpty(), language) else null,
            url = release?.url?.takeIf { channel == UpdateChannel.APK },
        )
    }

    /**
     * Bildirim: kart çıkacak bir sürüm var, uygulama ön planda değil ve bu sürüm için daha önce bildirim gitmedi.
     */
    fun shouldNotify(offer: AppUpdateOffer?, foreground: Boolean, notifiedVersion: String?): Boolean =
        offer != null && !foreground && (notifiedVersion == null || Versions.isNewer(offer.version, notifiedVersion))

    /** TV kartı "önemli" mi: TV'deki sürüm `update.tv.min`'in altında (sürüm bildirmeyen eski TV de altında sayılır). */
    fun tvImportant(tvVersion: String?, tv: TvRelease?): Boolean {
        val min = tv?.min ?: return false
        return tvVersion == null || Versions.isNewer(min, tvVersion)
    }
}

/** Not dilini seçer: tam eşleşme, eski/yeni kod eşleri (in↔id, tl↔fil, iw↔he), sonra en; o da yoksa not gösterilmez. */
object UpdateNotes {
    private val aliases = mapOf("in" to "id", "id" to "in", "tl" to "fil", "fil" to "tl", "iw" to "he", "he" to "iw")

    fun pick(notes: Map<String, String>, language: String): String? {
        if (notes.isEmpty()) return null
        val l = language.trim().lowercase().replace('_', '-')
        val base = l.substringBefore('-')
        for (k in listOfNotNull(l, base, aliases[base], "en")) notes[k]?.let { return it }
        return null
    }
}

/** İndirme ilerlemesi: "12 / 28 MB · %43" biçiminin parçaları (MB = 1 048 576 bayt, tam sayıya yuvarlanır). */
object DownloadProgress {
    private const val MB = 1_048_576L

    fun mb(bytes: Long): String = ((bytes.coerceAtLeast(0) + MB / 2) / MB).toString()

    /** Yuvarlanır; bitmeden 100 yazılmaz. */
    fun percent(done: Long, total: Long): Int {
        if (total <= 0) return 0
        val d = done.coerceIn(0, total)
        if (d >= total) return 100
        return ((d * 100 + total / 2) / total).toInt().coerceAtMost(99)
    }

    /** [pattern]: dil dosyasındaki biçim, ör. "%1$s / %2$s MB · %%%3$d". Toplam bilinmiyorsa null (çağıran yalnız MB yazar). */
    fun format(pattern: String, done: Long, total: Long?): String? {
        if (total == null || total <= 0) return null
        return String.format(java.util.Locale.ROOT, pattern, mb(done.coerceAtMost(total)), mb(total), percent(done, total))
    }
}
