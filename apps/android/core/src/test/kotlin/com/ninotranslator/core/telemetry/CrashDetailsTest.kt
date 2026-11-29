// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.core.telemetry

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream

class CrashDetailsTest {
    // Küçük protobuf yazıcı (tombstone.proto alan numaralarıyla deneme girdisi üretmek için).
    private class W {
        val out = ByteArrayOutputStream()
        fun varint(v: Long) { var x = v; while (true) { if (x and 0x7F.inv().toLong() == 0L) { out.write(x.toInt()); return }; out.write(((x and 0x7F) or 0x80).toInt()); x = x ushr 7 } }
        fun int(n: Int, v: Long) = apply { varint((n.toLong() shl 3) or 0); varint(v) }
        fun bytes(n: Int, b: ByteArray) = apply { varint((n.toLong() shl 3) or 2); varint(b.size.toLong()); out.write(b) }
        fun str(n: Int, s: String) = bytes(n, s.toByteArray())
        fun fixed64(n: Int) = apply { varint((n.toLong() shl 3) or 1); repeat(8) { out.write(0) } }
        fun done(): ByteArray = out.toByteArray()
    }

    private fun frame(file: String, fn: String, off: Long, pc: Long) = W().int(1, pc).int(2, pc + 0x1000).str(4, fn).int(5, off).str(6, file).done()

    private fun thread(id: Long, name: String, vararg frames: ByteArray) = W().int(1, id).str(2, name).also { w -> frames.forEach { w.bytes(4, it) } }.done()

    private fun entry(key: Long, thread: ByteArray) = W().int(1, key).bytes(2, thread).done()

    @Test fun nativeAbortMessageSignalAndCrashingThreadFrames() {
        val other = thread(100, "main", frame("/system/lib64/libc.so", "__epoll_pwait", 8, 0x10))
        val crashing = thread(4242, "nino-xbox",
            frame("/apex/com.android.runtime/lib64/bionic/libc.so", "abort", 164, 0x5f2a4),
            frame("/data/app/~~x==/com.ninotranslator.mobile-y==/lib/arm64/libjingle_peerconnection_so.so", "", 0, 0x1234))
        val tomb = W().int(1, 1).str(2, "fingerprint").int(5, 4000).int(6, 4242)
            .bytes(10, W().int(1, 6).str(2, "SIGABRT").done())
            .str(14, "Check failed: !jni->ExceptionCheck() Error during callback")
            .fixed64(30)
            .bytes(16, entry(100, other)).bytes(16, entry(4242, crashing)).done()
        val n = CrashDetails.parseTombstone(tomb)!!
        assertEquals("SIGABRT", n.signal)
        assertEquals("nino-xbox", n.thread)
        assertEquals("Check failed: !jni->ExceptionCheck() Error during callback", n.abort)
        assertEquals(2, n.frames.size)
        val lines = n.lines()
        assertEquals("SIGABRT, iş parçacığı nino-xbox", lines[0])
        assertTrue(lines[1].startsWith("iptal mesajı: Check failed"))
        assertEquals("#00 libc.so pc 5f2a4 abort+164", lines[2])
        assertEquals("#01 libjingle_peerconnection_so.so pc 1234", lines[3])
    }

    @Test fun brokenOrEmptyTombstoneIsNull() {
        assertNull(CrashDetails.parseTombstone(byteArrayOf(0x0A, 0x7F, 0x01)))
        assertNull(CrashDetails.parseTombstone(ByteArray(0)))
    }

    @Test fun javaLinesHaveClassAndFramesButNoMessage() {
        val e = IllegalStateException("gizli metin", RuntimeException("iç mesaj"))
        val lines = CrashDetails.javaLines(e)
        assertEquals("java.lang.IllegalStateException", lines[0])
        assertTrue(lines.any { it == "neden: java.lang.RuntimeException" })
        assertTrue(lines.none { it.contains("gizli") || it.contains("iç mesaj") })
        assertTrue(lines[1].startsWith("  at "))
    }
}
