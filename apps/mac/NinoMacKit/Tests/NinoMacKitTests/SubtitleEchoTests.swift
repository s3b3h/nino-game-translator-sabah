// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import XCTest
@testable import NinoMacKit

/// Altyazı satırının ekran öğesi (kart, köşe, görev şeridi, ipucu, bildirim) olarak ikinci kez çizilmemesi
/// (24 Kasım çift altyazı bildirimleri, GTA 6: f4da6dcb, e2022065).
final class SubtitleEchoTests: XCTestCase {
    func testSameLineAsSubtitleIsEcho() {
        var e = SubtitleEcho()
        e.note("Even if you're not a member yet, you still get a Manifestick", at: 1_000)
        // Aynısı, parçası, farklı okunuşu (OCR farkı) ve büyük/küçük harf farkı yankıdır.
        XCTAssertTrue(e.echoes("Even if you're not a member yet, you still get a Manifestick", now: 1_500))
        XCTAssertTrue(e.echoes("you still get a Manifestick", now: 1_500))
        XCTAssertTrue(e.echoes("EVEN IF YOURE NOT A MEMBER YET YOU STILL GET A MANIFESTlCK", now: 1_500))
    }

    func testOwnTextIsNotEcho() {
        var e = SubtitleEcho()
        e.note("Bitch, do I look like a cop to you?", at: 0)
        XCTAssertFalse(e.echoes("Open the Manifestick kit", now: 500))
        XCTAssertFalse(e.echoes("Go to the store.", now: 500))
        XCTAssertFalse(e.echoes("cop", now: 500)) // çok kısa kaynak karşılaştırılmaz
    }

    func testOldSubtitlesExpire() {
        var e = SubtitleEcho()
        e.note("Somebody told me, but I don't remember.", at: 0)
        XCTAssertTrue(e.echoes("Somebody told me, but I don't remember.", now: 7_000))
        XCTAssertFalse(e.echoes("Somebody told me, but I don't remember.", now: 9_000))
    }

    func testKeepsSeveralRecentLines() {
        var e = SubtitleEcho()
        e.note("Somebody told me, but I don't remember.", at: 0)
        e.note("Bitch, do I look like a cop to you?", at: 2_000)
        XCTAssertTrue(e.echoes("Somebody told me, but I don't remember.", now: 3_000))
        XCTAssertTrue(e.echoes("do I look like a cop to you", now: 3_000))
    }

    /// Öğe altyazıdan önce çizildiyse altyazı gelince kalkar; başka öğe kalır.
    func testElementDrawnBeforeSubtitleIsDropped() {
        var g = EchoGuard()
        let box = GameReading.Box(left: 0.4, top: 0.4, right: 0.6, bottom: 0.5)
        let card = GameReading.ScreenElement(kind: .messageCard, id: "card", box: box, text: "Üye olmasan da Manifestick alırsın")
        let hint = GameReading.ScreenElement(kind: .hint, id: "hint:open", box: box, text: "Kiti aç")
        g.record(card, source: "Even if you're not a member yet, you still get a Manifestick")
        g.record(hint, source: "Open the kit")
        XCTAssertTrue(g.echoed(in: [card, hint], now: 0).isEmpty, "altyazı yokken hiçbir şey kalkmaz")
        g.echo.note("Even if you're not a member yet, you still get a Manifestick", at: 100)
        XCTAssertEqual(g.echoed(in: [card, hint], now: 200).map(\.id), ["card"])
        XCTAssertTrue(g.echoed(in: [hint], now: 300).isEmpty)
    }
}

/// Gerçek okuma hattı (NinoCore `Reader`) + `ScreenOverlays`: sol üst köşe okuyucusu altyazı satırını da okuyor.
final class SubtitleEchoOverlayTests: XCTestCase {
    struct Translator: SubtitleTranslating {
        func translate(_ sentence: String) async -> SessionTranslation { SessionTranslation(text: "TR: " + sentence, origin: .engine) }
    }

    /// Alana göre satır: sol üst köşede `corner`, altyazı alanında `subtitle` (kare oranından alan içine çevrilir).
    struct AreaReader: GameReading.TextReader {
        let corner: String
        let subtitle: String?
        func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double) async throws -> [GameReading.Line] {
            let line: GameReading.Line
            if area == GameReading.Corners.topLeftBox {
                line = GameReading.Line(corner, confidence: 0.95, box: GameReading.Box(left: 0.03, top: 0.22, right: 0.30, bottom: 0.25))
            } else if let subtitle, area.bottom > 0.9 {
                line = GameReading.Line(subtitle, confidence: 0.95, box: GameReading.Box(left: 0.28, top: 0.86, right: 0.72, bottom: 0.90))
            } else { return [] }
            guard let b = line.box, b.top >= area.top, b.bottom <= area.bottom else { return [] }
            return [GameReading.Line(line.text, confidence: 0.95, box: b.local(in: area))]
        }
    }

    final class Output: DisplayOutput, @unchecked Sendable {
        private let lock = NSLock()
        private var items: [String] = []
        func show(_ payload: ShowPayload) async throws {}
        func clear(id: Int?) async throws {}
        func send(_ event: NinoEvent) async throws {
            if case let .screen(p) = event { lock.withLock { items.append(p.items.map(\.text).joined(separator: " | ")) } }
        }
        var screens: [String] { lock.withLock { items } }
    }

    static func image() -> CGImage {
        let ctx = CGContext(data: nil, width: 64, height: 36, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.2, green: 0.2, blue: 0.25, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 36))
        return ctx.makeImage()!
    }

    /// Okuma ~6 sn (100 ms adımlarla) sürer; görülen altyazılar ve TV'ye giden ekran öğeleri döner.
    func run(corner: String, subtitle: String?) async throws -> (subtitles: [String], screens: [String]) {
        let clock = GameReading.ManualClock()
        var cfg = GameReading.Reader.Configuration(gameKey: "test")
        cfg.region = GameReading.Region(preset: .bottom)
        cfg.plan = .always
        let text = AreaReader(corner: corner, subtitle: subtitle)
        let reader = GameReading.Reader(textReader: text, clock: clock, configuration: cfg)
        let output = Output()
        let overlays = ScreenOverlays(reader: reader, textReader: text, phone: nil,
                                      translator: OverlayTranslator(translator: Translator()), output: output, clock: clock)
        let image = Self.image()
        var subtitles: [String] = []
        for _ in 0..<60 {
            let out = await reader.process(GameReading.ImageFrame(image))
            for e in out.events { if case let .subtitleStarted(s) = e { subtitles.append(s.text) } }
            await overlays.frame(image, events: out.events, skipped: out.skipped)
            try await Task.sleep(for: .milliseconds(15))
            clock.advance(100)
        }
        return (subtitles, output.screens)
    }

    /// Çift altyazı (24 Kasım, GTA 6): altyazı satırı köşede de okunur; TV'ye köşe öğesi olarak gitmez.
    func testSubtitleReadInCornerIsNotDrawnAgain() async throws {
        let line = "Even if you're not a member yet, you still get a Manifestick"
        let r = try await run(corner: line, subtitle: line)
        XCTAssertFalse(r.subtitles.isEmpty, "altyazı okunmalı")
        XCTAssertFalse(r.screens.contains { $0.contains("Manifestick") }, "screen: \(r.screens)")
    }

    /// Altyazı olmayan köşe yazısı eskisi gibi çizilir.
    func testOwnCornerTextStillShows() async throws {
        let r = try await run(corner: "Open the Manifestick kit", subtitle: "Bitch, do I look like a cop to you?")
        XCTAssertFalse(r.subtitles.isEmpty, "altyazı okunmalı")
        XCTAssertTrue(r.screens.contains { $0.contains("TR: Open the Manifestick kit") }, "screen: \(r.screens)")
    }
}
