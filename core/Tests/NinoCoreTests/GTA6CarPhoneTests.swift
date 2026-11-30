// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

#if canImport(Vision)
import CoreGraphics
import ImageIO
import XCTest
@testable import NinoCore

/// Kullanıcının GTA 6 kareleri (23 Kasım 00:50, Mac deneme-4, 1280 genişlik): araç içi birinci şahıs görünüm, telefon
/// sağ elde ekranın ortasında-sağında büyük ve hafif eğik (Donnie sohbeti). Canlıda hiç telefon öğesi gelmedi; bu
/// karelerle telefon bulunur, sohbet okunur ve panel telefonun soluna kurulur (yer/boyut sorunu yok).
final class GTA6CarPhoneTests: XCTestCase {
    static let names = ["cp-00-50-24-151", "cp-00-50-28-188", "cp-00-50-30-190"]

    static func image(_ name: String) throws -> CGImage {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "jpg", subdirectory: "Resources/gta6-car-phone"))
        let src = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
    }

    static let messages = [
        "SBW off Sunbelt Highway cmon", "I'll smooth this shit over. Dnt u worry ur pretty lil head.", "Good luck",
        "Im the Don Diddler, amigo. I got this!", "Lmk how it goes", "Dropped some stuff off at your place.",
        "Left you another package",
    ]

    func testCarPhoneChatIsTranslatedLeftOfPhone() async throws {
        for name in Self.names {
            let img = try Self.image(name)
            let px = try XCTUnwrap(GR.PhonePixels.from(img, width: 240, height: 135))
            let phone = try XCTUnwrap(GR.PhoneFinder.find(px), "\(name): telefon bulunmadı")
            // Oyundaki telefon ekranı (1920 karede ≈ x 1115–1525): 0,58–0,79.
            XCTAssertEqual(phone.box.left, 0.58, accuracy: 0.015, name)
            XCTAssertEqual(phone.box.right, 0.79, accuracy: 0.015, name)

            let clock = GR.ManualClock(1_000)
            let t = FakePhoneTranslator()
            t.asksPool = false
            let w = GR.PhoneWatcher(textReader: GR.CPUTextReader(), clock: clock, memory: .init(directory: nil, language: "tr"),
                                    translator: t, rectangles: GR.VisionRectangleDetector())
            _ = await w.setPhoneGame(true)
            var els: [GR.ScreenElement] = []
            for k in 0..<3 where els.isEmpty {
                clock.nowMs = 1_000 + k * 1_500
                els = await w.round(GR.ImageFrame(img))?.elements ?? []
            }
            if els.isEmpty, (try? await GR.CPUTextReader().read(GR.ImageFrame(img), area: phone.box, scale: 1))?.isEmpty ?? true {
                throw XCTSkip("Vision bu ortamda yazı okumadı")
            }
            XCTAssertTrue(els.contains { $0.text == "Donnie" }, "\(name): \(els.map(\.text))")
            for m in Self.messages {
                XCTAssertTrue(els.contains { $0.text == "TR " + m }, "\(name): \(m) yok; \(els.map(\.text))")
            }
            // Panel telefonun solunda: telefon ekranına binmez, ekrandan taşmaz.
            for e in els {
                XCTAssertLessThanOrEqual(e.box.right, phone.box.left + 0.002, "\(name): \(e.text)")
                XCTAssertGreaterThanOrEqual(e.box.left, 0, "\(name): \(e.text)")
            }
        }
    }

    /// 23 Kasım 01:07, Dunk sohbeti (telefon eğik, sol elde): başlık çubuğu (gri) ekran kutusunun üstünde kalıyordu;
    /// başlık sistem satırı "🔒 Messages encrypted" (kilit `&` okunur) sanılıyor, başlığın altı sayılan ilk balonun ilk
    /// satırı ("Hey man, it's Dunk. Lucia gave") atılıyordu: yalnız "me ur #" çevriliyordu. Sistem satırı gösterilmez.
    func testDunkChatHeaderAndFirstBubble() async throws {
        let img = try Self.image("dunk-01-07-26")
        let clock = GR.ManualClock(1_000)
        let t = FakePhoneTranslator()
        t.asksPool = false
        let w = GR.PhoneWatcher(textReader: GR.CPUTextReader(), clock: clock, memory: .init(directory: nil, language: "tr"),
                                translator: t, rectangles: GR.VisionRectangleDetector())
        _ = await w.setPhoneGame(true)
        var els: [GR.ScreenElement] = []
        for k in 0..<3 where els.isEmpty {
            clock.nowMs = 1_000 + k * 1_500
            els = await w.round(GR.ImageFrame(img))?.elements ?? []
        }
        if els.isEmpty, (try? await GR.CPUTextReader().read(GR.ImageFrame(img), area: .full, scale: 1))?.isEmpty ?? true {
            throw XCTSkip("Vision bu ortamda yazı okumadı")
        }
        let texts = els.map(\.text)
        XCTAssertTrue(texts.contains("Dunk"), "\(texts)")
        XCTAssertFalse(texts.contains { $0.lowercased().contains("encrypted") }, "\(texts)")
        XCTAssertTrue(texts.contains("TR Hey man, it's Dunk. Lucia gave me ur #"), "\(texts)")
        XCTAssertFalse(texts.contains("TR me ur #"), "\(texts)")
        XCTAssertTrue(texts.contains("TR Hey Dunk. Sounds good."), "\(texts)")
        // Sistem satırı tek başına da başlık olmaz.
        let fake = GR.PhoneLocation(box: GR.Box(left: 0.40, top: 0.20, right: 0.60, bottom: 0.85))
        XCTAssertNil(GR.PhoneScreen.header([GR.Line("& Messages encrypted", confidence: 1, box: GR.Box(left: 0.45, top: 0.22, right: 0.55, bottom: 0.25))],
                                           phone: fake))
    }

    /// 23 Kasım 03:40 (`gta6-mask-0340/well-well-well.jpg`): kadının koyu üstü koyu temalı telefon sanılıyor (PhoneFinder
    /// x 0,56–0,75), telefon maskesi altyazının ilk satırını karartıyordu. Koyu temalı bulunuş telefon yazısı okunmadan
    /// maske/telefon yeri olmaz; bu karede yazı yok.
    func testDarkClothingIsNotAPhone() async throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "well-well-well", withExtension: "jpg", subdirectory: "Resources/gta6-mask-0340"))
        let src = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
        let px = try XCTUnwrap(GR.PhonePixels.from(img, width: 240, height: 135))
        // Piksel kuralı koyu alanı hâlâ aday görür (koyu tema); doğrulama izleyicide.
        if let f = GR.PhoneFinder.find(px) { XCTAssertTrue(f.dark) }
        let clock = GR.ManualClock(1_000)
        let w = GR.PhoneWatcher(textReader: GR.CPUTextReader(), clock: clock, memory: .init(directory: nil, language: "tr"),
                                translator: nil, rectangles: GR.VisionRectangleDetector())
        _ = await w.setPhoneGame(true)
        for k in 0..<3 {
            clock.nowMs = 1_000 + k * 700
            _ = await w.round(GR.ImageFrame(img))
            let ctx = await w.context(for: GR.ImageFrame(img), now: clock.nowMs)
            XCTAssertNil(ctx.box, "koyu giysi telefon maskesi olmaz (tur \(k))")
            XCTAssertFalse(ctx.seenWithin10s)
        }
        let box = await w.phoneBox(withinMs: 3_000)
        XCTAssertNil(box)
        let seen = await w.phoneSeen(withinMs: 10_000)
        XCTAssertFalse(seen)
    }

    /// Takılan (dönmeyen) okuma telefonu kalıcı kör etmez: süre dolunca tur biter, terk edilen okuma dönünce telefon
    /// yeniden okunur. Eskiden `reading` bayrağı açık kalıyor, telefon uygulama yeniden açılana dek okunmuyordu.
    func testHungReadDoesNotBlindPhoneForever() async throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["CI"] == "true" && ProcessInfo.processInfo.operatingSystemVersion.majorVersion < 27,
                      "Vision eski macOS'ta bu gerçek kareyi farklı okuyor; test macOS 27 ve sonrasında çalışır")
        let img = try Self.image(Self.names[0])
        let gate = Gate()
        let reader = HangOnceReader(gate: gate)
        let clock = GR.ManualClock(1_000)
        let t = FakePhoneTranslator()
        t.asksPool = false
        var settings = GR.PhoneWatcher.Settings()
        settings.readTimeoutMs = 200
        let w = GR.PhoneWatcher(textReader: reader, clock: clock, memory: .init(directory: nil, language: "tr"),
                                translator: t, settings: settings)
        _ = await w.setPhoneGame(true)
        let started = Date()
        let first = await w.round(GR.ImageFrame(img))
        XCTAssertNil(first)
        XCTAssertLessThan(Date().timeIntervalSince(started), 3, "takılan okuma beklenmez")
        clock.nowMs += 1_500
        let second = await w.round(GR.ImageFrame(img))
        XCTAssertNil(second, "terk edilen okuma dönmeden yenisi gönderilmez")
        await gate.open()
        try await Task.sleep(nanoseconds: 200_000_000)
        var u: GR.PhoneUpdate?
        for _ in 0..<3 where u?.elements?.isEmpty ?? true {
            clock.nowMs += 1_500
            u = await w.round(GR.ImageFrame(img))
        }
        if u == nil, (try? await GR.CPUTextReader().read(GR.ImageFrame(img), area: .full, scale: 1))?.isEmpty ?? true {
            throw XCTSkip("Vision bu ortamda yazı okumadı")
        }
        XCTAssertTrue(u?.elements?.contains { $0.text == "Donnie" } == true, "\(u?.elements?.map(\.text) ?? [])")
    }

    actor Gate {
        private var opened = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if opened { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() { opened = true; waiters.forEach { $0.resume() }; waiters = [] }
    }

    /// İlk okuma kapı açılana dek döner; sonrakiler gerçek okuma.
    final class HangOnceReader: GR.TextReader, @unchecked Sendable {
        let gate: Gate
        private let lock = NSLock()
        private var calls = 0
        init(gate: Gate) { self.gate = gate }
        func read(_ frame: GR.Frame, area: GR.Box, scale: Double) async throws -> [GR.Line] {
            let first = lock.withLock { calls += 1; return calls == 1 }
            if first { await gate.wait(); return [] }
            return try await GR.CPUTextReader().read(frame, area: area, scale: scale)
        }
    }
}
#endif
