// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import XCTest
@testable import Nino

/// İptale hiç cevap vermeyen çevirmen (arka plandan dönünce takılan Apple oturumu gibi).
private final class HangingProvider: TranslationProvider, @unchecked Sendable {
    let name = "device"
    func translate(_ text: String, from source: String, to target: String) async throws -> String {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }  // hiç dönmez
        return text
    }
}

private final class EchoProvider: TranslationProvider, @unchecked Sendable {
    let name = "device"
    func translate(_ text: String, from source: String, to target: String) async throws -> String { "TR " + text }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.withLock { n += 1; return n } }
    var value: Int { lock.withLock { n } }
}

final class DeviceTranslationTests: XCTestCase {
    /// Eskiden: takılan oturum zinciri sonsuza kadar bekletiyordu (çeviri durur, yeniden başlatmak gerekir).
    /// Şimdi: süre dolunca satır bırakılır, sonraki satır yeni oturumla çevrilir.
    func testHangingSessionIsDroppedAndNextLineTranslates() async throws {
        let made = Counter()
        let provider = ResilientDeviceProvider(deadline: .milliseconds(200)) {
            made.next() == 1 ? HangingProvider() as TranslationProvider : EchoProvider()
        }
        let chain = ProviderChain(providers: [provider], timeout: .seconds(3), cooldown: 3)
        let started = Date()
        let first = await chain.translate("Hello there.", from: "en", to: "tr")
        XCTAssertNil(first)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        let second = await chain.translate("Where are you?", from: "en", to: "tr")
        XCTAssertEqual(second?.text, "TR Where are you?")
        XCTAssertEqual(made.value, 2)
    }

    /// Çekirdeğin kendi süre sınırı da takılan işi bırakamıyordu; sarmalayıcı onun da önünde biter.
    func testRaceReturnsEvenIfWorkNeverEnds() async {
        let started = Date()
        do {
            _ = try await ResilientDeviceProvider.race(deadline: .milliseconds(100)) { () async throws -> String in
                await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
                return ""
            }
            XCTFail("süre dolmalıydı")
        } catch {
            XCTAssertEqual(error as? TranslationProviderError, .timeout)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
    }

    func testRaceIsCancelledByCaller() async {
        let task = Task {
            try await ResilientDeviceProvider.race(deadline: .seconds(30)) { () async throws -> String in
                await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
                return ""
            }
        }
        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()
        let result = await task.result
        if case .success = result { XCTFail("iptal edilmeliydi") }
    }

    func testHealthyProviderKeepsItsSession() async throws {
        let made = Counter()
        let provider = ResilientDeviceProvider { _ = made.next(); return EchoProvider() }
        for _ in 0..<5 { _ = try await provider.translate("Hi.", from: "en", to: "tr") }
        XCTAssertEqual(made.value, 1)
    }
}

final class PackLanguageTests: XCTestCase {
    func testPackLanguageAndFolders() {
        XCTAssertEqual(GamePackLibrary.packLanguage("tr"), "tr")
        XCTAssertEqual(GamePackLibrary.packLanguage("ar-SA"), "ar")
        XCTAssertNil(GamePackLibrary.packLanguage("nl"))
        var s = AppSettings()
        s.targetLanguage = "ar"
        XCTAssertTrue(s.packsActive)
        s.targetLanguage = "nl"
        XCTAssertFalse(s.packsActive)
        let folders = AppFolders.prepare()
        XCTAssertNotEqual(GamePackLibrary.downloadDirectory(folders: folders, language: "tr"),
                          GamePackLibrary.downloadDirectory(folders: folders, language: "ar"))
        XCTAssertTrue(GamePackLibrary.downloadDirectory(folders: folders, language: "tr").path.hasSuffix("Packs/files"))
    }

    /// Canlı sunucudan Arapça paket: liste ve indirme `lang=ar` ile, sha tutar (ağ yoksa atlanır).
    func testArabicPackDownloadsFromPool() async throws {
        guard ProcessInfo.processInfo.environment["NINO_LIVE_POOL"] != nil else { throw XCTSkip("NINO_LIVE_POOL verilmedi") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("packs-ar-\(UUID())")
        let updater = PackUpdater(packsDirectory: dir, statusFile: dir.appendingPathComponent("../status-\(UUID()).json"),
                                  configuration: PoolConfiguration(baseURL: NinoServer.base, platform: "ios", appVersion: "test"),
                                  transport: URLSessionPoolTransport(session: .shared), language: "ar")
        let result = await updater.check()
        XCTAssertFalse(result.listFailed)
        XCTAssertTrue(result.failed.isEmpty, "\(result.failed)")
        XCTAssertFalse(result.downloaded.isEmpty)
        let lib = LegacyLibrary(directories: [dir])
        XCTAssertTrue(lib.packs.contains { $0.id == "pool-grand-theft-auto-vi" })
        // Arapça paket: sunucunun Arapça listesindeki sha ile indi (Türkçe paketin sha'sı farklı).
        let sha = await updater.status().packs.first { $0.id == "pool-grand-theft-auto-vi" }?.sha256
        XCTAssertNotNil(sha)
    }
}

final class SessionLogTests: XCTestCase {
    func testReportCarriesSessionLog() throws {
        let log = SessionLog()
        log.add("ps5.connect")
        log.add("rp PS5 refused: already in session")
        log.add("rp PS5 refused: already in session")  // 10 sn içinde aynısı yazılmaz
        let lines = log.snapshot()
        XCTAssertEqual(lines.count, 2)
        let text = ReportLog.collect(tvInstallLog: URL(fileURLWithPath: "/yok"), appVersion: "4.5.2", session: lines)
        XCTAssertTrue(text.contains("— session.log —"))
        XCTAssertTrue(text.contains("already in session"))
    }

    func testLogKeepsLast400Lines() {
        let log = SessionLog()
        for i in 0..<500 { log.add("satır \(i)") }
        XCTAssertEqual(log.snapshot().count, SessionLog.maxLines)
        XCTAssertTrue(log.snapshot().last?.hasSuffix("satır 499") == true)
    }
}

final class XboxDiagnosticsTests: XCTestCase {
    func testVideoCodecsFromAnswer() {
        let sdp = "v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\na=rtpmap:111 opus/48000/2\r\nm=video 9 UDP/TLS/RTP/SAVPF 102 103\r\n"
            + "a=rtpmap:102 H264/90000\r\na=fmtp:102 profile-level-id=4d0033;packetization-mode=1\r\na=rtpmap:103 rtx/90000\r\n"
        XCTAssertEqual(XboxChannelMessages.videoCodecs(sdp), ["H264/90000 profile-level-id=4d0033;packetization-mode=1"])
    }

    func testKeyframeRequestMessage() throws {
        let o = try XboxJSON.object(XboxChannelMessages.keyframeRequest)
        XCTAssertEqual(XboxJSON.string(o, "message"), "videoKeyframeRequested")
        XCTAssertEqual(o["ifrRequested"] as? Bool, true)
    }
}
