// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.update

/**
 * Sunucunun duyurduğu telefon sürümü (`/v1/config` → `update.android`). [min]: bunun altı "önemli güncelleme";
 * [latest]: yayındaki son sürüm; [size]: APK boyutu (bayt); [notes]: dil → kısa not; [url]: APK adresi (yoksa GitHub).
 */
data class AppRelease(
    val min: String? = null,
    val latest: String? = null,
    val size: Long? = null,
    val notes: Map<String, String> = emptyMap(),
    val url: String? = null,
)

/** TV uygulaması için duyuru (`update.tv`). */
data class TvRelease(val min: String? = null, val latest: String? = null)

/** `update` bloğu. Blok yoksa [parse] null döner; o zaman son bilinen değer korunur. */
data class UpdateBlock(val android: AppRelease? = null, val tv: TvRelease? = null) {
    companion object {
        /** [root]: `/v1/config` cevabının tamamı (ya da yalnız `{ "update": … }`). */
        fun parse(root: Map<*, *>): UpdateBlock? {
            val u = root["update"] as? Map<*, *> ?: return null
            val a = u["android"] as? Map<*, *>
            val t = u["tv"] as? Map<*, *>
            return UpdateBlock(
                android = a?.let {
                    AppRelease(
                        min = version(it["min"]),
                        latest = version(it["latest"]),
                        size = (it["size"] as? Number)?.toLong()?.takeIf { s -> s > 0 },
                        notes = (it["notes"] as? Map<*, *>).orEmpty().entries
                            .mapNotNull { (k, v) -> (k as? String)?.let { key -> (v as? String)?.trim()?.takeIf { n -> n.isNotEmpty() }?.let { key.lowercase() to it } } }
                            .toMap(),
                        url = (it["url"] as? String)?.trim()?.takeIf { s -> s.startsWith("http://") || s.startsWith("https://") },
                    )
                },
                tv = t?.let { TvRelease(version(it["min"]), version(it["latest"])) },
            )
        }

        private fun version(v: Any?): String? =
            (v as? String)?.trim()?.removePrefix("v")?.removePrefix("V")?.takeIf { it.isNotEmpty() && it[0].isDigit() }
    }
}

/** Sürüm adı karşılaştırması: "4.5.0" < "4.10.0"; ön sürüm eki ("-beta.3") aynı çekirdekte küçük sayılır. */
object Versions {
    private fun core(v: String) = v.trim().removePrefix("v").removePrefix("V").substringBefore('+').substringBefore('-')
        .split('.').map { it.toIntOrNull() ?: 0 }

    fun compare(a: String, b: String): Int {
        val x = core(a); val y = core(b)
        for (i in 0 until maxOf(x.size, y.size)) {
            val p = x.getOrElse(i) { 0 }; val q = y.getOrElse(i) { 0 }
            if (p != q) return p.compareTo(q)
        }
        val pa = a.substringBefore('+').contains('-'); val pb = b.substringBefore('+').contains('-')
        return when { pa == pb -> 0; pa -> -1; else -> 1 }
    }

    fun isNewer(candidate: String, current: String): Boolean = compare(candidate, current) > 0
}
