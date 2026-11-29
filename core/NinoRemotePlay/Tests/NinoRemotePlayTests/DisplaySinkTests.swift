// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CRemotePlay
import Foundation
import XCTest
@testable import NinoRemotePlay

/// PS5 "akışta gösterilemeyen içerik" mesajı yollayınca kütüphane `display_sink.cantdisplay_cb`'yi koşulsuz çağırır
/// (ctrl.c). Kurulmamışsa NULL'a atlanıyordu: Mac 4.5.1 çökme raporu ctrl_thread_func+1180, adres 0.
final class DisplaySinkTests: XCTestCase {
    func testSessionGetsCantDisplayCallback() throws {
        var info = ChiakiConnectInfo()
        info.ps5 = true
        let host = strdup("127.0.0.1")
        defer { free(host) }
        info.host = UnsafePointer(host)
        chiaki_connect_video_profile_preset(&info.video_profile, CHIAKI_VIDEO_RESOLUTION_PRESET_720p, CHIAKI_VIDEO_FPS_PRESET_30)
        info.audio_video_disabled = CHIAKI_AUDIO_DISABLED
        let s = UnsafeMutablePointer<ChiakiSession>.allocate(capacity: 1)
        defer { s.deallocate() }
        guard chiaki_session_init(s, &info, nil) == CHIAKI_ERR_SUCCESS else { throw XCTSkip("oturum kurulamadı") }
        defer { chiaki_session_fini(s) }
        // Kütüphanenin kendi hali: geri çağırma yok (çöken durum).
        XCTAssertNil(s.pointee.display_sink.cantdisplay_cb)

        RemotePlaySession.installDisplaySink(s)
        let cb = try XCTUnwrap(s.pointee.display_sink.cantdisplay_cb)
        // ctrl.c'nin yaptığı çağrılar: göster(e)mez / gösterebilir.
        cb(s.pointee.display_sink.user, true)
        cb(s.pointee.display_sink.user, false)
    }
}
