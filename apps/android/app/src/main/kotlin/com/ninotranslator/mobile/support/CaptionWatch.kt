// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.support

import com.ninotranslator.core.reading.live.CaptionDiag
import com.ninotranslator.mobile.data.Nino

/** Son oturumun "iki çeviri" sayacı ([CaptionDiag]); sorun bildiriminin tespitlerine bir satır. */
object CaptionWatch {
    val diag = CaptionDiag()

    fun sessionStarted() = diag.reset()

    fun line(): String? = runCatching { diag.line(Nino.settingsOrNull()?.stackPrevious ?: true) }.getOrNull()
}
