// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation
import XCTest
@testable import NinoCore

/// Süreç içi Vision'ın sonsuza dek takılması (23 Kasım 00:29): okuma hattı tek sıradır ve okumayı bekler; bekçi
/// ikinci bir okuma gelmesini beklediği için hiç devreye girmiyordu. Artık her okumanın süresi var.
final class GameReadingVisionHangTests: XCTestCase {
    private typealias GR = GameReading

    private func fastLimits() -> GR.GuardedTextReader.Limits {
        var l = GR.GuardedTextReader.Limits()
        l.readTimeoutMs = 200
        l.coldReadTimeoutMs = 600
        l.fallbackTimeoutMs = 300
        l.cpuTimeoutMs = 300
        return l
    }

    private func ms(since t: DispatchTime) -> Int { Int((DispatchTime.now().uptimeNanoseconds - t.uptimeNanoseconds) / 1_000_000) }

    /// Asıl okuyucu (Vision) üçüncü okumada sonsuza dek takılır. O kare süresi dolunca atlanır, sonraki okumalar
    /// yedekten gelir; asıl okuyucu sonunda dönse bile ona bir daha gidilmez.
    func testHungPrimarySwitchesToFallbackWithinDeadline() async throws {
        let primary = StallingReader(text: "asil") { $0 == 3 ? .forever : .now }
        let fallback = StallingReader(text: "yedek") { _ in .now }
        let events = EventLog()
        let guarded = GR.GuardedTextReader(primary: primary, fallback: fallback, clock: GR.SystemClock(), limits: fastLimits())
        await guarded.setEventHandler { events.add($0) }

        for _ in 0..<2 { _ = try await guarded.read(FakeFrame(1), area: .full, scale: 1) }
        let t0 = DispatchTime.now()
        do { _ = try await guarded.read(FakeFrame(2), area: .full, scale: 1); XCTFail("takılan kare atlanmalıydı") }
        catch { XCTAssertEqual(error as? GR.WatchdogError, .busy) }
        let lines = try await guarded.read(FakeFrame(3), area: .full, scale: 1)
        XCTAssertEqual(lines.map(\.text), ["yedek"])
        XCTAssertLessThan(ms(since: t0), 3_000, "3 sn içinde yedeğe geçmeliydi")
        let mode = await guarded.mode
        XCTAssertEqual(mode, .fallback)
        let retired = await guarded.primaryRetired
        XCTAssertTrue(retired)
        guard case let .primaryHung(ms, to, read)? = events.all.first else { return XCTFail("olay yok") }
        XCTAssertEqual(ms, 200)
        XCTAssertEqual(to, .fallback)
        XCTAssertEqual(read.area, .full)
        XCTAssertNil(read.kind)

        // Vision sonunda dönse de (ya da "döndü" dense de) süreç içi Vision'a geri dönülmez.
        primary.releaseAll()
        await guarded.primaryRecovered()
        for i in 0..<20 {
            let l = try await guarded.read(FakeFrame(10 + i), area: .full, scale: 1)
            XCTAssertEqual(l.map(\.text), ["yedek"])
        }
        XCTAssertEqual(primary.calls, 3)
    }

    /// İlk okuma modelleri yükler: ısınma süresi kısa okuma süresinden uzundur, yavaş ilk okuma takılma sayılmaz.
    func testColdFirstReadGetsLongerAllowance() async throws {
        let primary = StallingReader(text: "asil") { $0 == 1 ? .after(ms: 400) : .now }
        let guarded = GR.GuardedTextReader(primary: primary, fallback: StallingReader(text: "yedek") { _ in .now },
                                           clock: GR.SystemClock(), limits: fastLimits())
        let first = try await guarded.read(FakeFrame(1), area: .full, scale: 1)
        XCTAssertEqual(first.map(\.text), ["asil"])
        let retired = await guarded.primaryRetired
        XCTAssertFalse(retired)
    }

    /// Yedek de takılırsa o kare atlanır; terk edilen çağrı dönmeden yedeğe yenisi gitmez (iş parçacığı birikmez).
    /// Yedek kendini yeniden başlatıp cevap verince (burada: takılan çağrı bırakılınca) okuma sürer.
    func testHungFallbackSkipsFramesUntilItRecovers() async throws {
        let primary = StallingReader(text: "asil") { _ in .forever }
        let fallback = StallingReader(text: "yedek") { $0 == 1 ? .forever : .now }
        let events = EventLog()
        var limits = fastLimits()
        limits.coldReadTimeoutMs = 200
        let guarded = GR.GuardedTextReader(primary: primary, fallback: fallback, clock: GR.SystemClock(), limits: limits)
        await guarded.setEventHandler { events.add($0) }

        await XCTAssertThrowsBusy { _ = try await guarded.read(FakeFrame(1), area: .full, scale: 1) } // asıl takıldı
        await XCTAssertThrowsBusy { _ = try await guarded.read(FakeFrame(2), area: .full, scale: 1) } // yedek takıldı
        await XCTAssertThrowsBusy { _ = try await guarded.read(FakeFrame(3), area: .full, scale: 1) } // yedek hâlâ dönmedi
        XCTAssertEqual(fallback.calls, 1)
        XCTAssertTrue(events.all.contains { if case .fallbackHung(300, _) = $0 { return true }; return false })

        fallback.releaseAll() // yedek süreç öldürülüp yeniden açıldı: bekleyen istek hata ile döner
        try await waitUntil { events.all.contains { if case .lateReturn(.fallback, _) = $0 { return true }; return false } }
        let lines = try await guarded.read(FakeFrame(4), area: .full, scale: 1)
        XCTAssertEqual(lines.map(\.text), ["yedek"])
        XCTAssertEqual(primary.calls, 1)
    }

    /// Paylaşılan durum: altyazı okuyucusu Vision'ın takıldığını görünce telefon okuyucusu da süreç içi Vision'a gitmez.
    func testSharedVisionStateRetiresOtherReaders() async throws {
        let vision = GR.InProcessVision()
        let primary = StallingReader(text: "asil") { _ in .forever }
        let a = GR.GuardedTextReader(primary: primary, fallback: StallingReader(text: "yedek") { _ in .now },
                                     clock: GR.SystemClock(), limits: fastLimits(), vision: vision)
        let phonePrimary = StallingReader(text: "telefon") { _ in .now }
        let b = GR.GuardedTextReader(primary: phonePrimary, fallback: StallingReader(text: "telefon-yedek") { _ in .now },
                                     clock: GR.SystemClock(), limits: fastLimits(), vision: vision)
        await XCTAssertThrowsBusy { _ = try await a.read(FakeFrame(1), area: .full, scale: 1) }
        XCTAssertTrue(vision.isHung)
        let lines = try await b.read(FakeFrame(1), area: .full, scale: 1)
        XCTAssertEqual(lines.map(\.text), ["telefon-yedek"])
        XCTAssertEqual(phonePrimary.calls, 0)
    }

    /// Bekleyen okuma görevi iptal edilince (oturum durdu) süre beklenmeden döner.
    func testCancelledReadReturnsPromptly() async throws {
        let guarded = GR.GuardedTextReader(primary: StallingReader(text: "asil") { _ in .forever },
                                           clock: GR.SystemClock(), limits: fastLimits())
        let t0 = DispatchTime.now()
        let task = Task { try await guarded.read(FakeFrame(1), area: .full, scale: 1) }
        try await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()
        _ = try? await task.value
        XCTAssertLessThan(ms(since: t0), 400)
    }

    /// Sürekli koşu: 400 kare, yedek ara ara (her 25 okumada bir) süresini aşar. Okuma hiç durmaz: başarılı iki
    /// okuma arası hiçbir zaman 1 sn'yi geçmez ve karelerin çoğu okunur.
    func testSoakWithIntermittentStalls() async throws {
        let primary = StallingReader(text: "asil") { $0 == 5 ? .forever : .now }
        let fallback = StallingReader(text: "yedek") { $0 % 25 == 0 ? .after(ms: 450) : .now }
        let guarded = GR.GuardedTextReader(primary: primary, fallback: fallback, clock: GR.SystemClock(), limits: fastLimits())
        var ok = 0, skipped = 0, maxGap = 0
        var lastOK = DispatchTime.now()
        for i in 0..<400 {
            do {
                _ = try await guarded.read(FakeFrame(i), area: .full, scale: 1)
                ok += 1
                maxGap = max(maxGap, ms(since: lastOK))
                lastOK = DispatchTime.now()
            } catch {
                XCTAssertEqual(error as? GR.WatchdogError, .busy)
                skipped += 1
                try await Task.sleep(nanoseconds: 30_000_000) // kare aralığı
            }
        }
        XCTAssertLessThan(maxGap, 1_000)
        XCTAssertGreaterThan(ok, 300) // takılan çağrı iptal edilmez, dönene dek kare atlanır
        XCTAssertEqual(primary.calls, 5)
        let mode = await guarded.mode
        XCTAssertEqual(mode, .fallback)
    }

    /// Takılmayı bildiren olay okumanın türünü (görev yerel etiketi), alanını ve kesilen görüntünün boyunu taşır.
    func testHangEventCarriesReadInfo() async throws {
        let events = EventLog()
        let guarded = GR.GuardedTextReader(primary: StallingReader(text: "asil") { _ in .forever },
                                           fallback: StallingReader(text: "yedek") { _ in .now },
                                           clock: GR.SystemClock(), limits: fastLimits())
        await guarded.setEventHandler { events.add($0) }
        let corner = GR.LabeledTextReader(base: guarded, label: "köşe")
        let area = GR.Box(left: 0, top: 0, right: 0.35, bottom: 0.25)
        let frame = GR.ImageFrame(VisionHangImages.solid(width: 1920, height: 1080))
        await XCTAssertThrowsBusy { _ = try await corner.read(frame, area: area, scale: 2) }
        guard case let .primaryHung(_, _, read)? = events.all.first else { return XCTFail("olay yok") }
        XCTAssertEqual(read.kind, "köşe")
        XCTAssertEqual(read.area, area)
        XCTAssertEqual(read.pixelWidth, 1344)
        XCTAssertEqual(read.pixelHeight, 540)
        XCTAssertNotNil(read.frame?.crop(area, scale: 2))
    }

    /// Tek sıra: aynı anda en çok bir istek; boşalınca önce altyazı, arka plan okuması sıra doluysa beklemez.
    func testVisionLaneSerializesWithPriority() async throws {
        let lane = GR.VisionLane()
        let order = OrderLog()
        let first = await lane.acquire(.normal)
        XCTAssertTrue(first)
        let phone = Task { await lane.acquire(.normal); order.add("telefon"); lane.release() }
        try await Task.sleep(nanoseconds: 30_000_000)
        let subtitle = Task { await lane.acquire(.subtitle); order.add("altyazı"); lane.release() }
        try await Task.sleep(nanoseconds: 30_000_000)
        let skipped = await lane.acquire(.background)
        XCTAssertFalse(skipped, "arka plan beklemez")
        XCTAssertEqual(lane.waiting, 2)
        lane.release()
        _ = await (phone.value, subtitle.value)
        XCTAssertEqual(order.all, ["altyazı", "telefon"])
        XCTAssertFalse(lane.isBusy)
    }

    /// Aynı anda okuyan çok okuyucu sıradan geçer: hiçbir anda iki istek birden çalışmaz.
    func testLaneReaderNeverOverlaps() async throws {
        let lane = GR.VisionLane()
        let probe = OverlapProbe()
        let readers = (0..<4).map { i in
            GR.LaneTextReader(base: probe, priority: i == 0 ? .subtitle : .normal, lane: lane)
        }
        await withTaskGroup(of: Void.self) { g in
            for r in readers {
                g.addTask { for _ in 0..<20 { _ = try? await r.read(FakeFrame(1), area: .full, scale: 1) } }
            }
        }
        XCTAssertEqual(probe.maxConcurrent, 1)
        XCTAssertEqual(probe.calls, 80)
    }

    /// Arama kartı sayacı ("Kirk 00:05", "00:06") yalnız ilerleyince alanın izi değişmez; altyazıdaki saat korunur.
    func testTickingClockLinesAreMasked() {
        XCTAssertTrue(GR.TickingClock.isClockLine("00:05"))
        XCTAssertTrue(GR.TickingClock.isClockLine("Kirk 00:05"))
        XCTAssertFalse(GR.TickingClock.isClockLine("Meet me at 10:30"))
        XCTAssertFalse(GR.TickingClock.isClockLine("I am in active pursuit of skunk ape"))
        let area = GR.Box(left: 0.065, top: 0.78, right: 0.985, bottom: 1)
        let lines = [GR.Line("I am in active pursuit of skunk ape", confidence: 0.9,
                             box: GR.Box(left: 0.2, top: 0.2, right: 0.7, bottom: 0.35)),
                     GR.Line("00:03", confidence: 0.9, box: GR.Box(left: 0.88, top: 0.6, right: 0.93, bottom: 0.7))]
        let masks = GR.TickingClock.masks(lines, area: area)
        XCTAssertEqual(masks.count, 1)
        let m = masks[0]
        XCTAssertGreaterThan(m.left, 0.85)
        XCTAssertGreaterThan(m.top, 0.9)

        // Aynı kare, yalnız sayaç bölgesi farklı: iz aynı; altyazı bölgesi farklı: iz değişir.
        let base = VisionHangImages.solid(width: 960, height: 540)
        let ticked = VisionHangImages.withPatch(base, frameBox: GR.Box(left: 0.88, top: 0.92, right: 0.92, bottom: 0.95))
        let newLine = VisionHangImages.withPatch(base, frameBox: GR.Box(left: 0.3, top: 0.83, right: 0.6, bottom: 0.86))
        func fp(_ img: CGImage) -> GR.Fingerprint {
            GR.TickingClock.fingerprintFrame(GR.ImageFrame(img), lastLines: lines, area: area).fingerprint(of: area)
        }
        XCTAssertEqual(fp(base), fp(ticked))
        XCTAssertNotEqual(fp(base), fp(newLine))
    }

    // MARK: Yardımcılar

    private func XCTAssertThrowsBusy(_ body: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line) async {
        do { try await body(); XCTFail("meşgul olmalıydı", file: file, line: line) }
        catch { XCTAssertEqual(error as? GR.WatchdogError, .busy, file: file, line: line) }
    }

    private func waitUntil(timeoutMs: Int = 2_000, _ cond: () -> Bool) async throws {
        let t0 = DispatchTime.now()
        while !cond() {
            if ms(since: t0) > timeoutMs { XCTFail("beklenen olmadı"); return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}

/// N'inci çağrıda hemen, gecikmeli ya da hiç dönmeyen okuyucu (1'den sayılır).
final class StallingReader: GameReading.TextReader, @unchecked Sendable {
    enum Behavior { case now, after(ms: Int), forever }
    private let lock = NSLock()
    private let text: String
    private let plan: (Int) -> Behavior
    private var count = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var released = false

    init(text: String, plan: @escaping (Int) -> Behavior) { self.text = text; self.plan = plan }

    var calls: Int { lock.withLock { count } }

    func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double) async throws -> [GameReading.Line] {
        let n = lock.withLock { count += 1; return count }
        switch plan(n) {
        case .now: break
        case let .after(ms): try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
        case .forever:
            // Vision gibi: iptale bakmaz.
            await withCheckedContinuation { c in
                let go: Bool = lock.withLock {
                    if released { return true }
                    waiting.append(c)
                    return false
                }
                if go { c.resume() }
            }
        }
        return [gline(text)]
    }

    func releaseAll() {
        let all: [CheckedContinuation<Void, Never>] = lock.withLock {
            released = true
            defer { waiting = [] }
            return waiting
        }
        for c in all { c.resume() }
    }
}

final class EventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [GameReading.GuardedTextReader.Event] = []
    func add(_ e: GameReading.GuardedTextReader.Event) { lock.withLock { events.append(e) } }
    var all: [GameReading.GuardedTextReader.Event] { lock.withLock { events } }
}

final class OrderLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String] = []
    func add(_ s: String) { lock.withLock { items.append(s) } }
    var all: [String] { lock.withLock { items } }
}

final class OverlapProbe: GameReading.TextReader, @unchecked Sendable {
    private let lock = NSLock()
    private var now = 0, peak = 0, count = 0
    var maxConcurrent: Int { lock.withLock { peak } }
    var calls: Int { lock.withLock { count } }
    func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double) async throws -> [GameReading.Line] {
        lock.withLock { now += 1; count += 1; peak = max(peak, now) }
        try? await Task.sleep(nanoseconds: 1_000_000)
        lock.withLock { now -= 1 }
        return []
    }
}

enum VisionHangImages {
    static func solid(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.8, green: 0.7, blue: 0.5, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    /// Kare içi oranlı kutuya beyaz yama (sol üst düzen).
    static func withPatch(_ image: CGImage, frameBox b: GameReading.Box) -> CGImage {
        let w = image.width, h = image.height
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: b.left * Double(w), y: (1 - b.bottom) * Double(h), width: b.width * Double(w), height: b.height * Double(h)))
        return ctx.makeImage()!
    }
}
