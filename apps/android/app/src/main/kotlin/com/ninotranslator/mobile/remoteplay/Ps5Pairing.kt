// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.remoteplay

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** Eşlenmiş PS5 ya da PS4 ([ps4]): veri katmanı bunu `secrets/console` olarak saklar (ikili alanlar base64). */
class PairedPs5(
    val host: String,
    val name: String,
    /** 16 bayt; içi sıfır baytla biten ASCII onaltılık sayı. */
    val registKey: ByteArray,
    /** 16 bayt ("morning"). */
    val morning: ByteArray,
    val ps4: Boolean = false,
) {
    fun withHost(newHost: String) = PairedPs5(newHost, name, registKey, morning, ps4)

    val isValid: Boolean get() = host.isNotBlank() && registKey.isNotEmpty() && registKey.size <= 16 && morning.size == 16
}

sealed interface PairResult {
    data class Success(val console: PairedPs5) : PairResult
    /** [reasonKey]: strings anahtarı (`pair_failed` içinde gösterilir); [detail] parantez içinde eklenir. */
    data class Failure(val reasonKey: String, val detail: String?) : PairResult
}

/**
 * PS5/PS4 eşleme: 8 haneli kod + 8 baytlık hesap kimliği. "PS5 yanıt vermedi" durumunda 500 ms arayla en çok 3 deneme.
 * [ps4]: aramada bulunan konsolun türü; bilinmiyorsa (elle yazılan adres) adrese kısa bir arama yapılır, yanıt yoksa PS5.
 */
class Ps5Pairing(private val finder: Ps5Finder = Ps5Finder()) {
    suspend fun pair(host: String, accountId: ByteArray, codeText: String, ps4: Boolean? = null): PairResult = withContext(Dispatchers.IO) {
        if (!RemotePlayNative.isReady) return@withContext PairResult.Failure("error_native", null)
        val address = NetworkAddresses.cleanManualAddress(host)
            ?: return@withContext PairResult.Failure("address_invalid", null)
        if (!PsnAccountId.isValid(accountId)) return@withContext PairResult.Failure("error_not_paired", null)
        val pin = PairingPin.parse(codeText) ?: return@withContext PairResult.Failure("regist_wrong_code", null)
        val isPs4 = ps4 ?: (finder.findBlocking(address, TYPE_SEARCH_MS).firstOrNull()?.ps4 ?: false)
        var attempt = 0
        while (true) {
            attempt++
            val r = RemotePlayNative.nativeRegister(address, accountId, pin, isPs4)
            val key = r.registKey
            val morning = r.morning
            if (r.code == NativeRegistResult.SUCCESS && key != null && morning != null) {
                val name = r.nickname?.trim().orEmpty().ifEmpty { if (isPs4) "PS4" else "PS5" }
                return@withContext PairResult.Success(PairedPs5(address, name, key, morning, isPs4))
            }
            val f = RegistReasons.classify(r.code, r.appReason, r.errorLines.toList())
            if (!f.retryable || attempt >= RegistReasons.MAX_ATTEMPTS) {
                return@withContext PairResult.Failure(f.reasonKey, f.detail)
            }
            delay(RegistReasons.RETRY_DELAY_MS)
        }
        @Suppress("UNREACHABLE_CODE")
        PairResult.Failure("regist_failed", null)
    }

    companion object {
        /** Elle yazılan adresin türünü öğrenmek için kısa arama. */
        const val TYPE_SEARCH_MS = 1_500
    }
}
