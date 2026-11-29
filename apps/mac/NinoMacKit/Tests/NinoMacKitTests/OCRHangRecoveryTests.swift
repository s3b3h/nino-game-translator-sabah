// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation
import ImageIO
import NinoCore
@testable import NinoMacKit
import XCTest

/// 23 Kasım 00:29: süreç içi Vision TextRecognition içinde sonsuza dek bekledi, okuma hattı tümüyle durdu.
/// Bu testler aynı takılmayı sahte okuyucularla yeniden üretir; gerçek uygulama ya da yedek süreç açılmaz.
final class OCRHangRecoveryTests: XCTestCase {
    private typealias GR = GameReading

    static func image(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.2, green: 0.3, blue: 0.4, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    private func ms(since t: DispatchTime) -> Int { Int((DispatchTime.now().uptimeNanoseconds - t.uptimeNanoseconds) / 1_000_000) }

    private func warmHelper(_ fake: FakeHelperProcess, readSeconds: Double = 3) async throws -> HelperOCRReader {
        var limits = HelperOCRReader.Limits()
        limits.readSeconds = readSeconds
        let helper = HelperOCRReader(limits: limits, onGiveUp: {}, launch: { fake.channel() })
        await helper.warmUp(with: Self.image(width: 40, height: 20))
        for _ in 0..<200 where await !helper.warm { try await Task.sleep(for: .milliseconds(10)) }
        let warm = await helper.warm
        XCTAssertTrue(warm)
        return helper
    }

    /// Uygulamadaki dizilim (ReadingWatch → bekçi → Vision | yedek süreç), varsayılan sınırlarla: Vision hiç dönmez.
    /// Okuma hattı 3 sn içinde yedekten okumaya devam eder; asıl okuyucuya bir daha gidilmez.
    func testHungVisionFallsBackToHelperWithinThreeSeconds() async throws {
        let fake = FakeHelperProcess()
        let helper = try await warmHelper(fake)
        let vision = HangAfter(goodReads: 2)
        let guarded = GR.GuardedTextReader(primary: vision, fallback: helper, clock: GR.SystemClock())
        let flags = LockedFlags()
        let watch = ReadingWatch(base: guarded) { flags.add($0) }
        let frame = GR.ImageFrame(Self.image(width: 80, height: 40))

        for _ in 0..<2 { _ = try await watch.read(frame, area: .full, scale: 1) }
        let t0 = DispatchTime.now()
        var lines: [GR.Line] = []
        while lines.isEmpty, ms(since: t0) < 5_000 {
            do { lines = try await watch.read(frame, area: .full, scale: 1) }
            catch { XCTAssertEqual(error as? GR.WatchdogError, .busy) }
        }
        XCTAssertEqual(lines.map(\.text), ["ok"])
        XCTAssertLessThan(ms(since: t0), 3_000, "3 sn içinde yedeğe geçmeliydi")
        for _ in 0..<10 { _ = try await watch.read(frame, area: .full, scale: 1) }
        XCTAssertEqual(vision.calls, 3)
        XCTAssertTrue(flags.all.isEmpty, "takılma 'macOS okuyamıyor' uyarısı açmaz")
    }

    /// Yedek süreç de cevap vermezse kendi sınırında öldürülüp yeniden açılır; yeni süreç cevap verince okuma sürer.
    func testHungHelperIsKilledAndRestarted() async throws {
        let fake = HangingHelperProcesses()
        var helperLimits = HelperOCRReader.Limits()
        helperLimits.readSeconds = 0.3
        let helper = HelperOCRReader(limits: helperLimits, onGiveUp: {}, launch: { fake.channel() })
        await helper.warmUp(with: Self.image(width: 40, height: 20))
        for _ in 0..<200 where await !helper.warm { try await Task.sleep(for: .milliseconds(10)) }
        let drops = LockedCount()
        await helper.setDropHandler { _, _ in drops.add() }
        var limits = GR.GuardedTextReader.Limits()
        limits.fallbackTimeoutMs = 600
        let vision = GR.InProcessVision()
        vision.markHung()
        let guarded = GR.GuardedTextReader(primary: HangAfter(goodReads: 0), fallback: helper, clock: GR.SystemClock(),
                                           limits: limits, vision: vision)
        let watch = ReadingWatch(base: guarded) { _ in }
        let frame = GR.ImageFrame(Self.image(width: 80, height: 40))

        fake.hangCurrent() // ilk süreç bundan sonra hiç cevap vermez
        let t0 = DispatchTime.now()
        do { _ = try await watch.read(frame, area: .full, scale: 1); XCTFail("cevapsız yedek: kare atlanmalı") }
        catch { XCTAssertEqual(error as? GR.WatchdogError, .busy) }
        XCTAssertLessThan(ms(since: t0), 1_000)
        XCTAssertEqual(drops.value, 1)

        var lines: [GR.Line] = []
        while lines.isEmpty, ms(since: t0) < 3_000 {
            do { lines = try await watch.read(frame, area: .full, scale: 1) }
            catch { try await Task.sleep(for: .milliseconds(30)) }
        }
        XCTAssertEqual(lines.map(\.text), ["ok"])
        XCTAssertEqual(fake.launched, 2, "yedek süreç öldürülüp yeniden açılmalı")
        XCTAssertEqual(fake.terminated, 1)
    }

    /// Bırakılan yedek (art arda üç düşüş) bir süre sonra yeniden denenir: süreç içi Vision kilitliyken tek okuyucu odur.
    func testGivenUpHelperRetriesAfterCooldown() async throws {
        let fake = FakeHelperProcess()
        var limits = HelperOCRReader.Limits()
        limits.readSeconds = 0.05
        limits.maxDrops = 1
        limits.retryAfterSeconds = 0.3
        let helper = HelperOCRReader(limits: limits, onGiveUp: {}, launch: { fake.channel() })
        let frame = GR.ImageFrame(Self.image(width: 40, height: 20))
        await helper.warmUp(with: frame.cgImage)
        for _ in 0..<200 where await !helper.warm { try await Task.sleep(for: .milliseconds(10)) }
        fake.silent = true
        _ = try? await helper.read(frame, area: .full, scale: 1)
        let gave = await helper.gaveUp
        XCTAssertTrue(gave)
        fake.silent = false
        do { _ = try await helper.read(frame, area: .full, scale: 1); XCTFail("bekleme süresinde bırakılmış olmalı") }
        catch { XCTAssertEqual(error as? HelperOCRReader.HelperError, .gaveUp) }
        try await Task.sleep(for: .milliseconds(350))
        _ = try? await helper.read(frame, area: .full, scale: 1) // yeniden dener (ısınma başlar)
        for _ in 0..<200 where await !helper.warm { try await Task.sleep(for: .milliseconds(10)) }
        let lines = try await helper.read(frame, area: .full, scale: 1)
        XCTAssertEqual(lines.map(\.text), ["ok"])
    }

    /// Sürekli koşu: gerçek okuma hattı (`GameReading.Reader` + `SubtitleSession.run`) 30 kare/sn akışta; Vision 20.
    /// okumada takılır, yedek arada bir yavaşlar. Hat hiç durmaz: kareler işlenmeye devam eder.
    func testSoakSessionKeepsProcessingThroughStalls() async throws {
        let fake = FakeHelperProcess()
        let helper = try await warmHelper(fake)
        var limits = GR.GuardedTextReader.Limits()
        limits.readTimeoutMs = 300
        limits.coldReadTimeoutMs = 300
        limits.fallbackTimeoutMs = 400
        let guarded = GR.GuardedTextReader(primary: HangAfter(goodReads: 20), fallback: SlowEvery(base: helper, every: 15, ms: 700),
                                           clock: GR.SystemClock(), limits: limits)
        var cfg = GR.Reader.Configuration()
        cfg.plan = .always
        let reader = GR.Reader(textReader: ReadingWatch(base: guarded) { _ in }, clock: GR.SystemClock(), configuration: cfg)
        let fps = LockedCount(), stalls = LockedCount()
        var options = SubtitleSession.Options()
        options.stallReportMs = 1_500
        let session = SubtitleSession(reader: reader, translator: SpeakerShowTests.ArabicTranslator(), output: SpeakerShowTests.Shows(),
                                      clock: GR.SystemClock(), options: options) { e in
            if case let .fps(n) = e, n > 0 { fps.add() }
            if case .readerStalled = e { stalls.add() }
        }
        let image = Self.image(width: 320, height: 180)
        let (frames, feed) = AsyncStream<Frame>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let run = Task { await session.run(frames) }
        for i in 0..<150 { // 5 sn
            feed.yield(Frame(image: image, index: i))
            try await Task.sleep(for: .milliseconds(33))
        }
        feed.finish()
        await run.value
        XCTAssertEqual(stalls.value, 0, "okuma hattı hiç takılı kalmamalı")
        XCTAssertGreaterThanOrEqual(fps.value, 3, "her saniye kare işlenmeli")
    }

    /// Bekçisiz takılan okuyucu: kareler gelirken hat durursa "okuyucu durdu" bildirilir (kare gelmiyor değil).
    func testSessionReportsReaderStallWhileFramesArrive() async throws {
        let hang = HangAfter(goodReads: 1)
        var cfg = GR.Reader.Configuration()
        cfg.plan = .always
        let reader = GR.Reader(textReader: hang, clock: GR.SystemClock(), configuration: cfg)
        let stalls = LockedCount()
        var options = SubtitleSession.Options()
        options.stallReportMs = 300
        let session = SubtitleSession(reader: reader, translator: SpeakerShowTests.ArabicTranslator(), output: SpeakerShowTests.Shows(),
                                      clock: GR.SystemClock(), options: options) { e in
            if case .readerStalled = e { stalls.add() }
        }
        let image = Self.image(width: 320, height: 180)
        let (frames, feed) = AsyncStream<Frame>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let run = Task { await session.run(frames) }
        for i in 0..<30 {
            feed.yield(Frame(image: image, index: i))
            try await Task.sleep(for: .milliseconds(33))
        }
        XCTAssertEqual(stalls.value, 1, "bir kez bildirilir")
        hang.release()
        feed.finish()
        await run.value
    }

    /// Teşhis: kareler geliyor ama okuyucu durmuşsa sebep `reader_stalled`; Vision takılıp yedeğe geçilince `vision_hang`.
    func testDiagNamesReaderStallAndVisionHang() {
        var w = DiagWatch()
        _ = w.record(.sessionStart, at: 0)
        _ = w.record(.ps5Connect, at: 1)
        _ = w.record(.ps5Frame(fps: 30), at: 2)
        _ = w.record(.readerStalled, at: 99)
        _ = w.record(.ps5Frame(fps: 0), at: 100)
        let stalled = w.advance(to: 200) + w.flush()
        XCTAssertEqual(stalled.first?.cause, "reader_stalled")

        var v = DiagWatch()
        _ = v.record(.sessionStart, at: 0)
        let hung = v.record(.ocrFallback(kind: "subtitle", area: [65, 780, 985, 1000], width: 1766, height: 238), at: 10) + v.flush()
        XCTAssertEqual(hung.map(\.rule), [.ocrStalled])
        XCTAssertEqual(hung.first?.cause, "vision_hang")
        XCTAssertEqual(hung.first?.state["readKind"], .string("subtitle"))
        XCTAssertEqual(hung.first?.state["areaT"], .int(780))
        XCTAssertEqual(hung.first?.state["cropW"], .int(1766))
    }

    // MARK: Varsayılan okuma ayrı süreçte (iki yardımcı)

    /// Her yardımcının kendi sahte süreç dizisi (`fakes[i]`).
    private func makePool(_ fakes: [HangingHelperProcesses], readSeconds: Double = 0.3,
                          recovered: @escaping @Sendable (StallCounter.Recovery) -> Void = { _ in })
        async throws -> (HelperPool, [HelperOCRReader], StallCounter) {
        var limits = HelperOCRReader.Limits()
        limits.readSeconds = readSeconds
        limits.maxDrops = Int.max
        let helpers = fakes.map { fake in HelperOCRReader(limits: limits, onGiveUp: {}, launch: { fake.channel() }) }
        let stalls = StallCounter(onRecovered: recovered)
        let pool = HelperPool(helpers: helpers, stalls: stalls)
        return (pool, helpers, stalls)
    }

    /// Isınmadan önce süreç içi yedek okur; yardımcılar ısınınca okumalar onlara geçer, süreç içi yedeğe gidilmez.
    func testHelperFirstUsesBackupOnlyUntilWarm() async throws {
        let fakes = [HangingHelperProcesses(), HangingHelperProcesses()]
        let (pool, helpers, stalls) = try await makePool(fakes)
        let backup = HangAfter(goodReads: 1_000)
        let reader = HelperFirstReader(pool: pool, role: .subtitle, backup: backup, stalls: stalls)
        let frame = GR.ImageFrame(Self.image(width: 80, height: 40))
        let first = try await reader.read(frame, area: .full, scale: 1)
        XCTAssertEqual(first.map(\.text), ["vision"], "ısınmadan: süreç içi yedek")
        for _ in 0..<200 { if await helpers[0].warm, await helpers[1].warm { break }; try await Task.sleep(for: .milliseconds(10)) }
        for _ in 0..<10 {
            let lines = try await reader.read(frame, area: .full, scale: 1)
            XCTAssertEqual(lines.map(\.text), ["ok"])
        }
        XCTAssertEqual(backup.calls, 1)
        XCTAssertEqual(fakes.map(\.launched), [1, 1], "iki yardımcı süreç")
    }

    /// Okuyan yardımcı takılır: o kare atlanır, sonraki kare hemen öteki (ısınmış) yardımcıdan okunur; takılan öldürülüp
    /// yeniden açılır. Takılma sayılır ve kurtarma süresi bildirilir.
    func testHungHelperSwitchesToWarmSpareImmediately() async throws {
        let fakes = [HangingHelperProcesses(), HangingHelperProcesses()]
        let recoveries = RecoveryLog()
        let (pool, helpers, stalls) = try await makePool(fakes) { recoveries.add($0) }
        let reader = HelperFirstReader(pool: pool, role: .subtitle, backup: HangAfter(goodReads: 1_000), stalls: stalls)
        let frame = GR.ImageFrame(Self.image(width: 80, height: 40))
        _ = try await reader.read(frame, area: .full, scale: 1)
        for _ in 0..<200 { if await helpers[0].warm, await helpers[1].warm { break }; try await Task.sleep(for: .milliseconds(10)) }
        _ = try await reader.read(frame, area: .full, scale: 1)
        let activeBefore = await pool.active

        fakes[activeBefore].hangCurrent() // okuyan süreç bundan sonra cevap vermez
        let t0 = DispatchTime.now()
        do { _ = try await reader.read(frame, area: .full, scale: 1); XCTFail("takılan kare atlanmalı") }
        catch { XCTAssertEqual(error as? GR.WatchdogError, .busy) }
        let lines = try await reader.read(frame, area: .full, scale: 1)
        XCTAssertEqual(lines.map(\.text), ["ok"])
        XCTAssertLessThan(ms(since: t0), 600, "yardımcı sınırı (0,3 sn) + öteki yardımcıdan bir okuma")
        let activeAfter = await pool.active
        XCTAssertNotEqual(activeAfter, activeBefore)
        XCTAssertEqual(stalls.total, 1)
        XCTAssertEqual(recoveries.all.count, 1)
        XCTAssertEqual(recoveries.all.first?.number, 1)
        XCTAssertLessThan(recoveries.all.first?.ms ?? 9_999, 600)
        XCTAssertEqual(OCRFallback.logLine(.recovered(recoveries.all[0])).prefix(16), "OCR takılma #1 (")
        // Takılan süreç öldürüldü ve yenisi açıldı.
        XCTAssertEqual(fakes[activeBefore].terminated, 1)
        XCTAssertEqual(fakes[activeBefore].launched, 2)
    }

    /// Okuyan yardımcı bozulur ve her okumaya hızla "okuyamadım" der (takılmaz, 29 Kasım 02:56'da böyle oldu ve okuma
    /// oyun boyunca durdu). Art arda 3 hatada öldürülüp yeniden açılır, okuma öteki yardımcıya geçer; "okunamıyor"
    /// uyarısı hiç açılmaz.
    func testFailingHelperIsRecycledAndWarningStaysOff() async throws {
        let fakes = [HangingHelperProcesses(), HangingHelperProcesses()]
        let (pool, helpers, stalls) = try await makePool(fakes)
        let warnings = LockedFlags()
        let reader = ReadingWatch(base: HelperFirstReader(pool: pool, role: .subtitle, backup: HangAfter(goodReads: 1_000),
                                                          stalls: stalls)) { warnings.add($0) }
        let frame = GR.ImageFrame(Self.image(width: 80, height: 40))
        _ = try await reader.read(frame, area: .full, scale: 1)
        for _ in 0..<200 { if await helpers[0].warm, await helpers[1].warm { break }; try await Task.sleep(for: .milliseconds(10)) }
        _ = try await reader.read(frame, area: .full, scale: 1)
        let broken = await pool.active
        fakes[broken].failCurrent()
        var errors = 0
        var good = 0
        for _ in 0..<20 {
            do { if try await reader.read(frame, area: .full, scale: 1).map(\.text) == ["ok"] { good += 1 } }
            catch { errors += 1 }
        }
        XCTAssertEqual(errors, HelperPool.failuresBeforeRecycle, "yalnız yenilemeden önceki 3 kare kaybolur")
        XCTAssertEqual(good, 20 - HelperPool.failuresBeforeRecycle)
        XCTAssertEqual(fakes[broken].terminated, 1, "bozuk yardımcı öldürüldü")
        let activeNow = await pool.active
        XCTAssertNotEqual(activeNow, broken)
        XCTAssertEqual(warnings.all, [], "okunamıyor uyarısı açılmamalı")
        XCTAssertEqual(OCRFallback.logLine(.helperRecycled(failures: 3)),
                       "Yedek OCR süreci art arda 3 kez okuyamadı; öldürüldü, yeniden açılıyor")
    }

    /// Sürekli koşu: 650 okuma, okuyan yardımcı her 100 okumada bir takılır. Her takılma sayılır, kurtarma 1 sn'nin
    /// altında, başarılı iki okuma arası hiç 1 sn'yi geçmez.
    func testSoakHelperPoolWithRepeatedHangs() async throws {
        let fakes = [HangingHelperProcesses(), HangingHelperProcesses()]
        let recoveries = RecoveryLog()
        let (pool, helpers, stalls) = try await makePool(fakes, readSeconds: 0.2) { recoveries.add($0) }
        let reader = HelperFirstReader(pool: pool, role: .subtitle, backup: HangAfter(goodReads: 1_000_000), stalls: stalls)
        let frame = GR.ImageFrame(Self.image(width: 80, height: 40))
        _ = try await reader.read(frame, area: .full, scale: 1)
        for _ in 0..<200 { if await helpers[0].warm, await helpers[1].warm { break }; try await Task.sleep(for: .milliseconds(10)) }
        var ok = 0, maxGap = 0
        var last = DispatchTime.now()
        for i in 1...650 {
            if i % 100 == 0 { fakes[await pool.active].hangCurrent() }
            do {
                _ = try await reader.read(frame, area: .full, scale: 1)
                ok += 1
                maxGap = max(maxGap, ms(since: last))
                last = DispatchTime.now()
            } catch {
                XCTAssertEqual(error as? GR.WatchdogError, .busy)
            }
        }
        XCTAssertEqual(stalls.total, 6)
        XCTAssertEqual(recoveries.all.count, 6)
        XCTAssertLessThan(recoveries.all.map(\.ms).max() ?? 9_999, 1_000)
        XCTAssertLessThan(maxGap, 1_000)
        XCTAssertGreaterThanOrEqual(ok, 640)
    }

    /// Uzun ölçüm (yalnız elle): gerçek yardımcı süreçlerle (`NINO_HELPER_SOAK` = Nino yürütülebiliri), kayıt
    /// karelerinin altyazı bölgesi `NINO_HELPER_SOAK_FRAMES` klasöründen, `NINO_HELPER_SOAK_SEC` sn boyunca okunur.
    /// Takılma sayısı, kurtarma süreleri ve okuma süreleri yazılır.
    func testLongSoakWithRealHelpers() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let exe = env["NINO_HELPER_SOAK"], let dir = env["NINO_HELPER_SOAK_FRAMES"] else {
            throw XCTSkip("uzun ölçüm: NINO_HELPER_SOAK ve NINO_HELPER_SOAK_FRAMES verilmedi")
        }
        let seconds = Double(env["NINO_HELPER_SOAK_SEC"] ?? "1200") ?? 1200
        var images: [CGImage] = []
        for f in try FileManager.default.contentsOfDirectory(atPath: dir).filter({ $0.hasSuffix(".png") }).sorted() {
            if let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: dir + "/" + f) as CFURL, nil),
               let img = CGImageSourceCreateImageAtIndex(src, 0, nil) { images.append(img) }
        }
        XCTAssertFalse(images.isEmpty)
        var limits = HelperOCRReader.Limits()
        limits.readSeconds = OCRFallback.helperReadSeconds
        limits.maxDrops = Int.max
        let url = URL(fileURLWithPath: exe)
        let helpers = (0..<2).map { _ in HelperOCRReader(limits: limits, onGiveUp: {}, launch: { try HelperChannel.launch(executable: url) }) }
        let recoveries = RecoveryLog()
        let stalls = StallCounter { recoveries.add($0) }
        let pool = HelperPool(helpers: helpers, stalls: stalls)
        let reader = HelperFirstReader(pool: pool, role: .subtitle, backup: HangAfter(goodReads: Int.max), stalls: stalls)
        let area = GR.Box(left: 0.066, top: 0.821, right: 0.982, bottom: 1)
        var times: [Double] = [], skipped = 0, i = 0
        let t0 = DispatchTime.now()
        while Double(ms(since: t0)) < seconds * 1000 {
            let frame = GR.ImageFrame(images[i % images.count])
            let s = DispatchTime.now()
            do {
                _ = try await reader.read(frame, area: area, scale: i % 7 == 6 ? 2 : 1)
                times.append(Double(ms(since: s)))
            } catch { skipped += 1 }
            i += 1
            try await Task.sleep(for: .milliseconds(100))
        }
        await pool.stop()
        let sorted = times.sorted()
        let avg = sorted.reduce(0, +) / Double(max(1, sorted.count))
        let p95 = sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
        print(String(format: "UZUN KOŞU: %.0f sn, okuma %d, atlanan %d, ort %.0f ms, p95 %.0f ms, en kötü %.0f ms, takılma %d, kurtarma %@",
                     seconds, sorted.count, skipped, avg, p95, sorted.last ?? 0, stalls.total,
                     recoveries.all.map { "\($0.ms) ms" }.joined(separator: ", ")))
    }

    func testLogLines() {
        let frame = GameReading.ImageFrame(Self.image(width: 1920, height: 1080))
        let read = GameReading.GuardedTextReader.ReadInfo(kind: "köşe", area: GameReading.Box(left: 0, top: 0, right: 0.35, bottom: 0.25),
                                                          scale: 1, frame: frame)
        XCTAssertEqual(OCRFallback.logLine(.watchdog(.primaryHung(ms: 2_500, to: .fallback, read: read), reader: "altyazı")),
                       "OCR takıldı (köşe, alan [0.000, 0.000, 0.350, 0.250], 672×270 px: Vision 2500 ms'de dönmedi) → "
                       + "yedek sürece geçildi; kare atlandı, okuma sürüyor. Süreç içi Vision uygulama yeniden açılana dek kullanılmıyor")
        XCTAssertTrue(OCRFallback.logLine(.helperRestarted(.timedOut, drops: 1)).contains("öldürüldü, yeniden açılıyor"))
    }
}

/// `goodReads` okumadan sonra (Vision gibi iptale bakmadan) hiç dönmeyen okuyucu.
final class HangAfter: GameReading.TextReader, @unchecked Sendable {
    private let lock = NSLock()
    private let goodReads: Int
    private var count = 0
    private var released = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    init(goodReads: Int) { self.goodReads = goodReads }
    var calls: Int { lock.withLock { count } }

    func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double) async throws -> [GameReading.Line] {
        let n = lock.withLock { count += 1; return count }
        if n > goodReads {
            await withCheckedContinuation { c in
                let go: Bool = lock.withLock {
                    if released { return true }
                    waiting.append(c)
                    return false
                }
                if go { c.resume() }
            }
        }
        return [GameReading.Line("vision", confidence: 0.9, box: GameReading.Box(left: 0.3, top: 0.8, right: 0.7, bottom: 0.86))]
    }

    func release() {
        let all: [CheckedContinuation<Void, Never>] = lock.withLock { released = true; defer { waiting = [] }; return waiting }
        for c in all { c.resume() }
    }
}

/// Her `every` okumada bir `ms` gecikir.
struct SlowEvery: GameReading.TextReader {
    let base: GameReading.TextReader
    let every: Int
    let ms: Int
    private let counter = LockedCount()
    init(base: GameReading.TextReader, every: Int, ms: Int) { self.base = base; self.every = every; self.ms = ms }

    func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double) async throws -> [GameReading.Line] {
        counter.add()
        if counter.value % every == 0 { try? await Task.sleep(for: .milliseconds(ms)) }
        return try await base.read(frame, area: area, scale: scale)
    }
}

final class LockedCount: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.withLock { n += 1 } }
    var value: Int { lock.withLock { n } }
}

final class LockedFlags: @unchecked Sendable {
    private let lock = NSLock()
    private var flags: [Bool] = []
    func add(_ f: Bool) { lock.withLock { flags.append(f) } }
    var all: [Bool] { lock.withLock { flags } }
}

/// Her `channel()` yeni bir sahte süreçtir; `hangCurrent` o anki süreci susturur (sonrakiler cevap verir).
final class HangingHelperProcesses: @unchecked Sendable {
    private let lock = NSLock()
    private var hungGeneration: Int?
    private var generation = 0
    private var kills = 0
    var launched: Int { lock.withLock { generation } }
    var terminated: Int { lock.withLock { kills } }
    func hangCurrent() { lock.withLock { hungGeneration = generation } }
    private var failingGeneration: Int?
    /// O anki süreç her isteğe hızla "okuyamadım" (ok: false) döner; sonrakiler düzgün.
    func failCurrent() { lock.withLock { failingGeneration = generation } }

    func channel() -> HelperChannel {
        let gen: Int = lock.withLock { generation += 1; return generation }
        let box = Box()
        let ch = HelperChannel(send: { [weak self] data in
            guard let self else { return }
            box.decoder.append(data)
            while let req = try? box.decoder.nextRequest() {
                if self.lock.withLock({ self.hungGeneration == gen }) { continue }
                let fails = self.lock.withLock { self.failingGeneration == gen }
                let resp = OCRWire.Response(id: req.id, ok: !fails, lines: fails ? [] : [GameReading.Line("ok")])
                let c = box.channel
                DispatchQueue.global().async { c?.onData?(resp.encoded()) }
            }
        }, terminate: { [weak self] in self?.lock.withLock { self?.kills += 1 } })
        box.channel = ch
        return ch
    }

    private final class Box: @unchecked Sendable {
        weak var channel: HelperChannel?
        var decoder = OCRWire.Decoder()
    }
}

final class RecoveryLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [StallCounter.Recovery] = []
    func add(_ r: StallCounter.Recovery) { lock.withLock { items.append(r) } }
    var all: [StallCounter.Recovery] { lock.withLock { items } }
}
