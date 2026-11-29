// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.tv;

import android.util.Base64;

import java.nio.charset.StandardCharsets;

/**
 * Eski TV uygulamasının kimliği. Yalnız eski kurulumu tanımak için kullanılır; uygulamanın hiçbir yerinde gösterilmez.
 * Kodda düz yazı olarak geçmesin diye base64 tutulur (masaüstü ve telefondaki LegacyNames ile aynı değer).
 */
final class LegacyNames {
    private LegacyNames() {}

    /** Eski TV uygulamasının paket kimliği. */
    static final String TV_PACKAGE = decode("Y29tLmNvdWNoc3Vicy50dg==");

    private static String decode(String value) {
        return new String(Base64.decode(value, Base64.DEFAULT), StandardCharsets.UTF_8);
    }
}
