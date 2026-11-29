// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.components

import org.junit.Assert.assertEquals
import org.junit.Test

/** Kod alanı Arapça ve Farsça klavyenin rakamlarını da alır (eskiden hiçbir şey yazılmıyordu). */
class LatinDigitsTest {
    @Test fun arabicIndicDigits() = assertEquals("12345678", latinDigits("١٢٣٤٥٦٧٨"))
    @Test fun persianDigits() = assertEquals("09", latinDigits("۰۹"))
    @Test fun latinAndOthersUntouched() = assertEquals("12a 3", latinDigits("12a 3"))
}
