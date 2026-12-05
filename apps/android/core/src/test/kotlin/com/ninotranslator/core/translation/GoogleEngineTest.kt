// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.translation

import com.ninotranslator.core.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

@Suppress("UNCHECKED_CAST")
class GoogleEngineTest {
    @Test fun requestAndResponse() {
        val http = FakeHttp { FakeHttp.json(200, """{"data":{"translations":[{"translatedText":"Merhaba"},{"translatedText":"Koş"}]}}""") }
        val e = GoogleEngine("abc123", http)
        assertEquals(listOf("Merhaba", "Koş"), e.translate(OnlineRequest(listOf("Hello", "Run"), TargetLanguage.TR)))
        val r = http.requests.single()
        assertTrue(r.url.startsWith("https://translation.googleapis.com/language/translate/v2?key=abc123"))
        val body = Json.parseObject(r.bodyText)
        assertEquals(listOf("Hello", "Run"), body["q"])
        assertEquals("en", body["source"]); assertEquals("tr", body["target"]); assertEquals("text", body["format"])
        assertTrue(e.supports(TargetLanguage.HI))
    }

    @Test fun errorsAndKeyTest() {
        val keyInvalid = """{"error":{"errors":[{"reason":"keyInvalid"}]}}"""
        val quota = """{"error":{"errors":[{"reason":"dailyLimitExceeded"}]}}"""
        val cases = listOf(
            400 to keyInvalid to KeyStatus.INVALID_KEY,
            403 to quota to KeyStatus.QUOTA,
            429 to "{}" to KeyStatus.QUOTA,
            500 to "{}" to KeyStatus.UNREACHABLE,
        )
        for ((codeBody, status) in cases) {
            val (code, body) = codeBody
            val e = GoogleEngine("k", FakeHttp { FakeHttp.json(code, body) })
            val error = runCatching { e.translate(OnlineRequest(listOf("x"), TargetLanguage.TR)) }.exceptionOrNull() as OnlineError
            assertEquals(status, error.status)
        }
        assertEquals(KeyStatus.VALID, GoogleEngine("k", FakeHttp { FakeHttp.json(200, """{"data":{"translations":[{"translatedText":"Merhaba"}]}}""") }).testKey())
        assertTrue(runCatching { GoogleEngine("k", FakeHttp { FakeHttp.json(200, """{"data":{"translations":[]}}""") })
            .translate(OnlineRequest(listOf("x"), TargetLanguage.TR)) }.isFailure)
    }
}
