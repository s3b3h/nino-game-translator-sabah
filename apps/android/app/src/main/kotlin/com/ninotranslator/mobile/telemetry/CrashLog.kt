// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.telemetry

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.util.Log
import com.ninotranslator.core.telemetry.CrashDetails
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Önceki çöküşlerin ayrıntısı, yalnız sorun bildirimi için (ölçüme gitmez). Sorun bildiriminin günlüğü yalnız o anki
 * sürecindir; çöken sürecin satırları orada yoktur. Bu yüzden açılışta işletim sisteminin çıkış kayıtları okunur:
 * yerel çöküşte (Android 12+) iptal mesajı ve çöken iş parçacığının ilk çerçeveleri, ANR'de ana iş parçacığının ilk
 * satırları, Java çöküşünde yakalayıcının yazdığı sınıf ve yığın. Son üç gün, en çok [KEEP] kayıt.
 */
object CrashLog {
    private const val TAG = "Nino"
    const val KEEP = 3
    const val MAX_SECTION = 1800
    private const val THREE_DAYS_MS = 3L * 24 * 3600 * 1000
    private const val SEP = "\n---\n"

    @Volatile private var dir: File? = null

    private fun store(d: File) = File(d, "crashes.txt")
    private fun seen(d: File) = File(d, "crashes-seen.txt")
    private fun java(d: File) = File(d, "java-crash.txt")

    /** Yakalanmamış Java istisnası (çökme yakalayıcıda, eşzamanlı ve kısa). */
    fun noteJava(d: File, pid: Int, version: String, error: Throwable) {
        runCatching {
            d.mkdirs()
            java(d).writeText("pid $pid\nsürüm $version\nişlem ${Thread.currentThread().name}\n" + CrashDetails.javaLines(error).joinToString("\n"))
        }
    }

    private val handled = HashSet<String>()

    /**
     * Yakalanıp uygulamayı kapatmayan istisna (ör. Xbox çözücüsü): sonraki sorun bildiriminde görünsün diye saklanır.
     * Her yer için süreç başına bir kez. Mesaj 160 karakterle yazılır (çerçeve/sistem metni; kişisel veri taşımaz).
     */
    fun noteHandled(what: String, error: Throwable) {
        val d = dir ?: return
        synchronized(handled) { if (!handled.add(what)) return }
        runCatching {
            val text = buildString {
                append("• ").append(format().format(Date())).append(" kurtarıldı: ").append(what)
                append(" · sürüm ").append(com.ninotranslator.mobile.BuildConfig.VERSION_NAME)
                error.message?.trim()?.takeIf { it.isNotEmpty() }?.let { append("\n  mesaj: ").append(it.take(160)) }
                CrashDetails.javaLines(error, maxFrames = 8).forEach { append("\n  ").append(it) }
            }
            text.lineSequence().forEach { Log.w(TAG, "yakalanan hata: $it") }
            synchronized(this) {
                val all = (read(d) + text).takeLast(KEEP)
                d.mkdirs(); store(d).writeText(all.joinToString(SEP))
            }
        }
    }

    /** Açılışta (IO'da): yeni çıkış kayıtlarını okur, saklar ve günlüğe yazar (bildirimin günlüğünde de görünsün). */
    fun collect(context: Context, d: File, previousPid: Int?, previousVersion: String?) {
        dir = d
        if (Build.VERSION.SDK_INT < 30) return
        val am = context.getSystemService(ActivityManager::class.java) ?: return
        val infos = runCatching { am.getHistoricalProcessExitReasons(context.packageName, 0, 10) }.getOrNull().orEmpty()
        val lastSeen = runCatching { seen(d).readText().trim().toLong() }.getOrDefault(0L)
        val now = System.currentTimeMillis()
        val fresh = infos.filter { it.timestamp > lastSeen && now - it.timestamp <= THREE_DAYS_MS && it.reason in REASONS }
            .sortedBy { it.timestamp }
        val javaText = runCatching { java(d).takeIf { it.exists() }?.readText() }.getOrNull()
        val entries = fresh.map { entry(it, javaText, previousVersion.takeIf { _ -> it.pid == previousPid }) }
        infos.maxOfOrNull { it.timestamp }?.let { t -> runCatching { d.mkdirs(); seen(d).writeText(maxOf(t, lastSeen).toString()) } }
        if (javaText != null) runCatching { java(d).delete() }
        if (entries.isEmpty()) { logStored(d); return }
        val all = (read(d) + entries).takeLast(KEEP)
        runCatching { d.mkdirs(); store(d).writeText(all.joinToString(SEP)) }
        logStored(d)
    }

    /** "Nino'nun tespitleri"ne eklenen bölüm; son üç günde çöküş yoksa null. */
    fun section(): String? {
        val d = dir ?: return null
        val list = read(d)
        if (list.isEmpty()) return null
        // Bildirim metni 4000'de kırpılır; diğer tespitlere yer kalsın diye en yeni kayıt başta, en çok 1800 karakter.
        return ("Önceki çöküşler:\n" + list.reversed().joinToString("\n")).take(MAX_SECTION)
    }

    private fun read(d: File): List<String> = runCatching { store(d).takeIf { it.exists() }?.readText() }.getOrNull()
        ?.split(SEP)?.map { it.trim() }?.filter { it.isNotEmpty() }?.filter { fresh(it) }.orEmpty()

    /** Kaydın ilk satırındaki tarih son üç gün içinde mi. */
    private fun fresh(entry: String): Boolean {
        val stamp = entry.lineSequence().firstOrNull()?.removePrefix("• ")?.take(16) ?: return true
        val t = runCatching { format().parse(stamp)?.time }.getOrNull() ?: return true
        return System.currentTimeMillis() - t <= THREE_DAYS_MS
    }

    private fun logStored(d: File) {
        read(d).forEach { e -> e.lineSequence().forEach { Log.w(TAG, "önceki çöküş: $it") } }
    }

    private fun format() = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.ROOT)

    private fun entry(info: ApplicationExitInfo, javaText: String?, previousVersion: String?): String = buildString {
        append("• ").append(format().format(Date(info.timestamp))).append(' ').append(reasonName(info.reason))
        if (info.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) append(" (").append(AppTelemetry.signalName(info.status)).append(')')
        previousVersion?.let { append(" · sürüm ").append(it) }
        append(" · pid ").append(info.pid)
        info.description?.trim()?.takeIf { it.isNotEmpty() }?.let { append("\n  ").append(it.take(200)) }
        when (info.reason) {
            ApplicationExitInfo.REASON_CRASH_NATIVE -> if (Build.VERSION.SDK_INT >= 31) {
                val bytes = runCatching { info.traceInputStream?.use { it.readBytes() } }.getOrNull()
                val parsed = bytes?.let { CrashDetails.parseTombstone(it) }
                when {
                    parsed != null -> parsed.lines().forEach { append("\n  ").append(it) }
                    bytes != null -> append("\n  kayıt ").append(bytes.size).append(" bayt, okunamadı")
                    else -> append("\n  işletim sistemi ayrıntı vermedi")
                }
            }
            ApplicationExitInfo.REASON_ANR -> {
                val text = runCatching { info.traceInputStream?.use { it.readBytes().toString(Charsets.UTF_8) } }.getOrNull()
                text?.let { anrMain(it) }?.forEach { append("\n  ").append(it) }
            }
            ApplicationExitInfo.REASON_CRASH -> javaText?.takeIf { it.startsWith("pid ${info.pid}\n") }?.lineSequence()?.drop(1)
                ?.take(CrashDetails.MAX_FRAMES + 8)?.forEach { append("\n  ").append(it) }
        }
    }

    /** ANR yığınından ana iş parçacığının ilk satırları. */
    fun anrMain(trace: String, max: Int = 14): List<String> {
        val lines = trace.lines()
        val start = lines.indexOfFirst { it.startsWith("\"main\"") }
        if (start < 0) return emptyList()
        return lines.drop(start).takeWhile { it.isNotBlank() }.take(max).map { it.trim() }
    }

    private val REASONS = setOf(ApplicationExitInfo.REASON_CRASH, ApplicationExitInfo.REASON_CRASH_NATIVE, ApplicationExitInfo.REASON_ANR)

    private fun reasonName(r: Int) = when (r) {
        ApplicationExitInfo.REASON_CRASH -> "Java çöküşü"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "yerel çöküş"
        ApplicationExitInfo.REASON_ANR -> "yanıt vermedi (ANR)"
        else -> "çıkış $r"
    }
}
