// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import XCTest
@testable import NinoMacKit

/// Telefon mesajı ve görev kartı çevirmeni: cihaz çevirmeni hata verirse (dil paketi yok) oturumun zinciri çevirir;
/// havuz soruları sırayla değil aynı anda sorulur.
final class OverlayTranslatorTests: XCTestCase {
    struct EchoTranslator: SubtitleTranslating {
        func translate(_ sentence: String) async -> SessionTranslation {
            SessionTranslation(text: "TR: " + sentence, origin: .engine)
        }
    }

    struct FailingDevice: TranslationProvider {
        var name: String { "device" }
        func translate(_ text: String, from source: String, to target: String) async throws -> String {
            throw TranslationProviderError.emptyResult
        }
    }

    struct WorkingDevice: TranslationProvider {
        var name: String { "device" }
        func translate(_ text: String, from source: String, to target: String) async throws -> String { "cihaz: " + text }
    }

    func testMissingLanguagePackFallsBackToSessionChain() async throws {
        let t = OverlayTranslator(translator: EchoTranslator(), device: FailingDevice())
        let out = try await t.translateOnDevice("Meet me at the docks.")
        XCTAssertEqual(out, "TR: Meet me at the docks.")
    }

    func testWorkingDeviceIsUsedFirst() async throws {
        let t = OverlayTranslator(translator: EchoTranslator(), device: WorkingDevice())
        let out = try await t.translateOnDevice("Meet me at the docks.")
        XCTAssertEqual(out, "cihaz: Meet me at the docks.")
    }

    func testPoolQuestionsAreAskedTogether() async throws {
        let transport = FakeSlowPoolTransport(delay: 0.4)
        let config = PoolConfiguration(baseURL: URL(string: "https://havuz.test")!, enabled: true, platform: "mac", appVersion: "1")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nino-ovtr-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let client = PoolClient(configuration: config, transport: transport,
                                translations: PoolTranslations(root: root, language: "tr"), install: "i")
        let t = OverlayTranslator(translator: EchoTranslator(), pool: .init(client: client, sharing: true))
        let texts = (0..<6).map { "Message number \($0) about the job tonight." }
        let start = Date()
        let answers = await t.askPool(texts, context: [])
        XCTAssertEqual(answers.count, 6)
        XCTAssertEqual(transport.count, 6) // gerçekten soruldu
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.4, "6 soru sırayla sorulsaydı ≥ 2,4 sn sürerdi")
    }
}

/// Her isteği `delay` saniye bekletip boş cevap veren havuz.
final class FakeSlowPoolTransport: PoolTransport, @unchecked Sendable {
    let delay: Double
    private let lock = NSLock()
    private var sent = 0
    var count: Int { lock.withLock { sent } }
    init(delay: Double) { self.delay = delay }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { sent += 1 }
        try await Task.sleep(for: .milliseconds(Int(delay * 1000)))
        let body = Data(#"{"ok":true,"translations":[]}"#.utf8)
        return (body, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}
