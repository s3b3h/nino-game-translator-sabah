// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

#if canImport(Vision)
import CoreGraphics
import ImageIO
import XCTest
@testable import NinoCore

/// GTA 6 duraklatma menüsü (23 Kasım 04:59, hata ayıklama kaydından; 960×540, 1920'ye büyütülür, üstünde Nino'nun
/// okuma kutusu çizili): `Retry Checkpoint` sağ üst bildirim sanılıp köşe öğesi olarak birkaç saniyede bir çevriliyordu.
/// Menü sağ sütundan da tanınır; menü açıkken köşeler okunmaz; menüden çıkınca köşeler hemen geri gelir.
final class GameReadingPauseCornerTests: XCTestCase {
    static func image(_ name: String) throws -> CGImage {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "jpg", subdirectory: "Resources/gta6-pause-corner"))
        let src = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        return GameReadingMenuExitTests.scaled(try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil)), width: 1920)
    }

    func testPauseMenuSuppressesCornersAndCornersReturnAfterExit() async throws {
        let menu = try ["pc-04-59-06-593", "pc-04-59-08-291", "pc-04-59-10-496"].map(Self.image)
        let clock = GR.ManualClock(0)
        var cfg = GR.Reader.Configuration()
        GR.GTA6Rules.apply(true, packGame: "gta-6", to: &cfg)
        let reader = GR.Reader(textReader: GR.VisionTextReader(), clock: clock, configuration: cfg)
        var cornerLines: [String] = []
        var notices: [String] = []
        // 20 sn menü (her 100 ms bir köşe turu denemesi).
        while clock.nowMs < 20_000 {
            let frame = GR.ImageFrame(menu[(clock.nowMs / 2_000) % menu.count])
            for e in await reader.readCorners(frame) {
                if case let .corner(_, lines) = e { cornerLines += lines.map(\.text) }
            }
            if await reader.lastMenuSearchAt == clock.nowMs, let n = GR.Corners.topRightNotice(await reader.lastMenuSearchLines) {
                notices.append(n.text)
            }
            let open = await reader.menuOpen
            if clock.nowMs > 1_000 { XCTAssertTrue(open, "menü açık sayılmalı (\(clock.nowMs) ms)") }
            clock.advance(100)
        }
        XCTAssertEqual(cornerLines, [], "menüde köşe okunmaz")
        XCTAssertEqual(notices, [], "menü satırı bildirim sayılmaz")
        // Menüden çıkış: sol üstte HUD yazısı olan oyun karesi; köşe en geç birkaç saniyede okunur.
        let game = GR.ImageFrame(try GameReadingMenuExitTests.image("bf-00-19-34-398", dir: "gta6-breakfast"))
        let exitAt = clock.nowMs
        var back: Int?
        while clock.nowMs < exitAt + 6_000, back == nil {
            for e in await reader.readCorners(game) {
                if case let .corner(.topLeft, lines) = e, lines.contains(where: { GR.Text.key($0.text).contains("personal vehicles") }) { back = clock.nowMs }
            }
            clock.advance(100)
        }
        let b = try XCTUnwrap(back, "menüden sonra köşe geri gelmedi")
        XCTAssertLessThanOrEqual(b - exitAt, 3_000)
    }

    func testPauseOptionsRecognizeMenu() {
        XCTAssertTrue(GR.Corners.isMenuScreen(["WELCOME TO VICE CITY", "Retry Checkpoint", "Restart Mission"]))
        XCTAssertFalse(GR.Corners.isMenuScreen(["Retry Checkpoint"]))
        XCTAssertNil(GR.Corners.topRightNotice([gline("Retry Checkpoint", gbox(0.75, 0.24, 0.97, 0.27))]))
        XCTAssertEqual(GR.Corners.topRightNotice([gline("Map updated", gbox(0.85, 0.20, 0.97, 0.23))])?.text, "Map updated")
    }
}
#endif
