// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import ImageIO
import XCTest
@testable import NinoCore

/// 23 Kasım 03:40: telefon maskesinin aşağı uzantısı (en çok 0,85) GTA 6'nın okuma alanına (üst 0,782) girip altyazının
/// ilk satırını yarısından kararttı; "just gonna take off with" → "just yura cane eif with" okundu.
final class GameReadingPhoneMaskClipTests: XCTestCase {
    private typealias GR = GameReading
    private let area = GR.Box(left: 0.065, top: 0.782, right: 0.982, bottom: 1)
    /// O karede telefon bulucunun bulduğu kutu (kadının koyu giysisi; `PhoneFinder.find`, gerçek kare).
    private let phone = GR.Box(left: 0.5579, top: 0.4148, right: 0.7552, bottom: 0.8519)

    func testMaskStopsAtReadingAreaTop() throws {
        let ctx = GR.PhoneContext(box: phone)
        let raw = try XCTUnwrap(ctx.maskBox)
        XCTAssertGreaterThan(raw.bottom, area.top, "eski maske alana giriyordu")
        let clipped = try XCTUnwrap(GR.PhoneMaskClip.mask(ctx, area: area))
        XCTAssertEqual(clipped.bottom, area.top, accuracy: 1e-9)
        XCTAssertEqual(clipped.top, raw.top, accuracy: 1e-9)
        // Telefon okuma alanının içinde başlıyorsa maske değişmez.
        let inside = GR.PhoneContext(box: GR.Box(left: 0.6, top: 0.8, right: 0.8, bottom: 0.95))
        XCTAssertEqual(GR.PhoneMaskClip.mask(inside, area: area), inside.maskBox)
        XCTAssertNil(GR.PhoneMaskClip.mask(.none, area: area))
    }

    #if canImport(Vision)
    /// Gerçek kare: telefon bulucu bu karede telefon bulur (kutu yukarıdaki); eski maskeyle uydurma, kesilmiş maskeyle
    /// doğru okunur.
    func testRealFrameReadsCorrectlyWithClippedMask() async throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "well-well-well", withExtension: "jpg",
                                                  subdirectory: "Resources/gta6-mask-0340"))
        let src = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
        let frame = GR.ImageFrame(image)
        let reader = GR.VisionTextReader()
        func read(_ mask: GR.Box?) async throws -> String {
            let f: GR.Frame = mask.map { GR.MaskedFrame(frame, mask: $0) } ?? frame
            return try await reader.read(f, area: area, scale: 1).map(\.text).joined(separator: " / ")
        }
        let px = try XCTUnwrap(GR.PhonePixels.from(image, width: GR.PhoneFinder.gridWidth, height: GR.PhoneFinder.gridHeight))
        let found = try XCTUnwrap(GR.PhoneFinder.find(px), "telefon bulucu bu karede (yanlışlıkla) telefon buluyor")
        XCTAssertEqual(found.box.bottom, phone.bottom, accuracy: 0.01)
        let ctx = GR.PhoneContext(box: found.box)
        let bad = try await read(ctx.maskBox)
        XCTAssertFalse(bad.contains("gonna take off"), "eski maske satırı kesiyordu: \(bad)")
        let good = try await read(GR.PhoneMaskClip.mask(ctx, area: area))
        XCTAssertEqual(good, "Well, well, well, I thought you guys were just gonna take off with / the money.")
    }
    #endif
}
