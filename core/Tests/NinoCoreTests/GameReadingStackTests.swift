// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

#if canImport(Vision)
import CoreGraphics
import ImageIO
import XCTest
@testable import NinoCore

/// GTA 6, 23 Kasım 00:20 ve 00:25 (deneme-4): üst üste dizilen konuşma. Kareler hata ayıklama kaydından (960×540,
/// üstünde Nino'nun okuma kutuları ve okunan/çeviri şeridi çizili; 1920'ye büyütülür), gerçek zamanlarıyla.
/// - 00:20:43 `so everyone is up in everybody's business.` küçük harfle sürdüğü ve üstündeki satır cümle bitirdiği için
///   "kırpılmış alt satır" sayılıp atılıyordu.
/// - 00:25 `Right. / But I'll tell you what... / if people…` iki üç noktalı satır yüzünden mesaj listesi sanılıyordu.
final class GameReadingStackTests: XCTestCase {
    static func frames(_ prefix: String) throws -> [(Int, CGImage)] {
        let dir = try XCTUnwrap(Bundle.module.url(forResource: "gta6-stack", withExtension: nil, subdirectory: "Resources"))
        return try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix(prefix) }.sorted().map { n in
            let p = n.dropFirst(3).dropLast(4).split(separator: "-").compactMap { Int($0) }
            let src = try XCTUnwrap(CGImageSourceCreateWithURL(dir.appendingPathComponent(n) as CFURL, nil))
            let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
            return (p[1] * 60_000 + p[2] * 1_000 + p[3], GameReadingMenuExitTests.scaled(img, width: 1920))
        }
    }

    func testLowercaseStackedLineIsRead() async throws {
        let r = await GameReadingMenuExitTests.replay(images: try Self.frames("st-00-20"))
        XCTAssertTrue(r.texts.contains { GR.Text.key($0).contains("so everyone is up in everybody s business") }, "\(r.texts)")
    }

    func testCenteredStackIsNotAMessageList() async throws {
        let r = await GameReadingMenuExitTests.replay(images: try Self.frames("st-00-25"))
        XCTAssertTrue(r.texts.contains { GR.Text.key($0).contains("if people get between us") }, "\(r.texts)")
        XCTAssertFalse(r.notes.contains { $0.reason == .messageList }, "\(r.journal)")
    }

    /// Kuralın kendisi: ortalanmış yığın liste değil; sola hizalı (telefon listesi) ya da telefon açıkken liste.
    func testCenteredStackRule() {
        func block(_ xs: [(Double, Double)]) -> [GR.Line] {
            ["Right.", "But I'll tell you what...", "if people get between us and what we need..."].enumerated().map { i, t in
                gline(t, gbox(xs[i].0, 0.70 + Double(i) * 0.04, xs[i].1, 0.73 + Double(i) * 0.04))
            }
        }
        let centered = block([(0.47, 0.53), (0.40, 0.60), (0.30, 0.70)])
        XCTAssertTrue(GR.Cards.isList(centered))
        XCTAssertTrue(GR.FilterChain.isCenteredSubtitleStack(centered, area: .full, phone: .none))
        XCTAssertFalse(GR.FilterChain.isCenteredSubtitleStack(centered, area: .full, phone: GR.PhoneContext(textSeenRecently: true)))
        let left = block([(0.30, 0.36), (0.30, 0.50), (0.30, 0.70)])
        XCTAssertFalse(GR.FilterChain.isCenteredSubtitleStack(left, area: .full, phone: .none))
        // Kırpılmış kuyruk yine atılır; ortalı uzun küçük harfli satır kalır.
        let head = gline("I'm not! You've got a gun pointed at Peaches' head.", gbox(0.2, 0.30, 0.8, 0.40))
        XCTAssertEqual(GR.Filters.dropClippedTail([head, gline("the best lcan.", gbox(0.47, 0.42, 0.6, 0.52))]).count, 1)
        XCTAssertEqual(GR.Filters.dropClippedTail([head, gline("so everyone is up in everybody's business.", gbox(0.3, 0.42, 0.7, 0.52))]).count, 2)
    }

    /// GTA 6'da varsayılan alanın sağ kenarı 0,99 (sağ alt bildirim kartı kesilmesin); kullanıcı alanına dokunulmaz.
    func testPhoneGameDefaultRegion() {
        var cfg = GR.Reader.Configuration()
        GR.GTA6Rules.apply(true, packGame: "gta-6", to: &cfg)
        XCTAssertEqual(cfg.region.box.right, 0.99, accuracy: 0.0001)
        GR.GTA6Rules.apply(false, packGame: nil, to: &cfg)
        XCTAssertEqual(cfg.region.preset, .bottom)
        var custom = GR.Reader.Configuration()
        custom.region = GTA6NotificationTests.region
        GR.GTA6Rules.apply(true, packGame: "gta-6", to: &custom)
        XCTAssertEqual(custom.region, GTA6NotificationTests.region)
    }

    /// Varsayılan (genişlemiş) alanla BuckMe bildirimi altyazı olmaz, mesaj kartı olarak kendi yolundan gider.
    func testNotificationCardStaysACardWithDefaultRegion() async throws {
        let names = [(13_394, "bm-00-29-13-394"), (15_457, "bm-00-29-15-457"), (19_500, "bm-00-29-19-500")]
        let frames = try names.map { ($0.0, try GTA6NotificationTests.image($0.1)) }
        let clock = GR.ManualClock(frames[0].0)
        var cfg = GR.Reader.Configuration()
        GR.GTA6Rules.apply(true, packGame: "gta-6", to: &cfg)
        let reader = GR.Reader(textReader: GR.VisionTextReader(), clock: clock, configuration: cfg)
        var subs: [String] = []
        var cards: [String] = []
        while clock.nowMs < frames.last!.0 + 1_000 {
            let i = frames.lastIndex { $0.0 <= clock.nowMs } ?? 0
            for e in await reader.process(GR.ImageFrame(frames[i].1)).events {
                switch e {
                case let .subtitleStarted(s), let .subtitleUpdated(s), let .subtitleCorrected(s): subs.append(s.text)
                case let .messageCard(c): cards.append(c.name)
                default: break
                }
            }
            clock.advance(100)
        }
        XCTAssertTrue(cards.contains("BuckMe"), "\(cards)")
        XCTAssertFalse(subs.contains { GR.Text.key($0).contains("family savings") || GR.Text.key($0).contains("buckme") }, "\(subs)")
    }
}
#endif
