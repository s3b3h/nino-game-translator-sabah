// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import XCTest
@testable import NinoCore

/// 29 Kasım 03:18, GTA 6 spor salonu: orta tonlu mavi zeminde ince beyaz altyazı "açık zeminde koyu yazı" (telefon
/// balonu) sanılıp atılıyordu ("Yeah, I remember. Um, are you training with anybody?" 0,3 sn göründü).
final class GTA6GymSubtitleTests: XCTestCase {
    func testWhiteSubtitleOnMidToneFloorIsNotPhoneBubble() throws {
        let img = try GameReadingMenuExitTests.image("gym-03-18-40", dir: "gta6-gym")
        let box = GameReading.Box(left: 0.34, top: 0.885, right: 0.66, bottom: 0.915)
        XCTAssertFalse(GameReading.FilterChain.darkOnLight(img, box: box))
    }

    /// Gerçek açık zemindeki koyu yazı (telefon balonu gibi) hâlâ yakalanır.
    func testDarkTextOnLightGroundStillDetected() throws {
        let w = 330, h = 60
        let ctx = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(gray: 0.9, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(gray: 0.1, alpha: 1)
        for i in stride(from: 0, to: w, by: 40) { ctx.fill(CGRect(x: i, y: 0, width: 10, height: h)) }
        let img = try XCTUnwrap(ctx.makeImage())
        XCTAssertTrue(GameReading.FilterChain.darkOnLight(img, box: GameReading.Box(left: 0, top: 0, right: 1, bottom: 1)))
    }
}
