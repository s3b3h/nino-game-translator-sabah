// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation
import NinoCore

// Varsayılan okuma ayrı süreçte (okuma-hatti.md §4.6). Vision'ın yazı tanıması arada bir TextRecognition içinde sonsuza
// dek bekliyor (23 Kasım 00:29, 01:09, 01:34, 01:52; Neural Engine'de de ekran kartında da). Süreç içinde takılan
// çağrı geri alınamaz; ayrı süreç ise öldürülüp yenisi açılabilir. Bu yüzden okumalar iki yardımcı sürece gider:
// biri altyazıyı okur, öteki ısınmış bekler (telefon okumaları ona gider). Okuyan takılınca öldürülüp yeniden açılır,
// okumalar hemen ötekine geçer. Ana süreç Vision'ı yalnız hiçbir yardımcı ısınmamışken (açılışın ilk saniyeleri) çağırır.

/// İki yardımcı süreçten oluşan havuz.
public actor HelperPool {
    public enum Role: Sendable { case subtitle, phone }

    private let helpers: [HelperOCRReader]
    /// Altyazının okunduğu yardımcı; öteki yedek (telefon okumaları ona).
    public private(set) var active = 0
    private let stalls: StallCounter
    private var onStall: (@Sendable (GameReading.GuardedTextReader.ReadInfo, String) -> Void)?
    /// Yardımcı başına art arda "okuyamadım" cevabı.
    private var failures: [Int]
    /// Bu kadar art arda hata veren yardımcı yeniden açılır.
    public static let failuresBeforeRecycle = 3
    private var onRecycle: (@Sendable (Int) -> Void)?

    /// Art arda hata veren yardımcı yeniden açılınca (günlük).
    public func setRecycleHandler(_ h: (@Sendable (Int) -> Void)?) { onRecycle = h }

    /// Yardımcı takılınca: takılan okumanın bilgisi ve sebep (günlük, teşhis, kesilmiş kare).
    public func setStallHandler(_ h: (@Sendable (GameReading.GuardedTextReader.ReadInfo, String) -> Void)?) { onStall = h }

    public init(helpers: [HelperOCRReader], stalls: StallCounter) {
        precondition(!helpers.isEmpty)
        self.helpers = helpers
        self.stalls = stalls
        self.failures = Array(repeating: 0, count: helpers.count)
    }

    /// Okur. Hiçbir yardımcı ısınmamışsa hepsini bu kareyle ısıtır ve `notWarm` atar (çağıran yedeğe gider).
    public func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double, role: Role) async throws -> [GameReading.Line] {
        guard let image = frame.crop(area, scale: scale) else { return [] }
        var warm: [Int] = []
        for i in helpers.indices where await helpers[i].warm { warm.append(i) }
        // Isınmamış yardımcılar arka planda ısınır (yeni açılan ya da hiç açılmamış).
        for i in helpers.indices where !warm.contains(i) { await helpers[i].warmUp(with: image) }
        guard !warm.isEmpty else { throw HelperOCRReader.HelperError.notWarm }
        if !warm.contains(active) { active = warm[0] }
        let standby = warm.first { $0 != active }
        let index = role == .subtitle ? active : (standby ?? active)
        do {
            let lines = try await helpers[index].read(frame, area: area, scale: scale)
            failures[index] = 0
            return lines
        } catch HelperOCRReader.HelperError.failed {
            // Yardımcının Vision'ı bozulmuş olabilir: hızlı hata takılma sayılmaz, süreç kendiliğinden yenilenmez.
            failures[index] += 1
            if failures[index] >= Self.failuresBeforeRecycle {
                failures[index] = 0
                await helpers[index].recycle()
                if index == active, let other = helpers.indices.first(where: { $0 != index }) { active = other }
                onRecycle?(Self.failuresBeforeRecycle)
            }
            throw HelperOCRReader.HelperError.failed
        } catch let e as HelperOCRReader.HelperError where e == .timedOut || e == .crashed {
            // Takılan yardımcı kendini öldürüp yeniden açtı; okumalar hemen ısınmış ötekine geçer.
            let cause = e == .timedOut ? "yardımcı süreç cevap vermedi" : "yardımcı süreç kapandı"
            stalls.began(cause)
            onStall?(GameReading.GuardedTextReader.ReadInfo(kind: GameReading.ReadLabel.current ?? (role == .subtitle ? "altyazı" : "telefon"),
                                                            area: area, scale: scale, frame: frame), cause)
            if index == active, let other = helpers.indices.first(where: { $0 != index }) { active = other }
            throw e
        }
    }

    public func stop() async { for h in helpers { await h.stop() } }
}

/// Takılma sayacı: oturum boyunca kaçıncı takılma, ilk okuyamayıştan sonraki ilk başarılı okumaya dek süre.
public final class StallCounter: @unchecked Sendable {
    public struct Recovery: Equatable, Sendable {
        public var number: Int
        public var ms: Int
        public var cause: String
    }

    private let lock = NSLock()
    private var count = 0
    private var pending: (since: UInt64, cause: String)?
    private let onRecovered: @Sendable (Recovery) -> Void

    public init(onRecovered: @escaping @Sendable (Recovery) -> Void) { self.onRecovered = onRecovered }

    public var total: Int { lock.withLock { count } }

    private static func nowMs() -> UInt64 { DispatchTime.now().uptimeNanoseconds / 1_000_000 }

    /// Takılma başladı (aynı takılma sürerken gelenler sayılmaz).
    public func began(_ cause: String) {
        lock.withLock {
            guard pending == nil else { return }
            count += 1
            pending = (Self.nowMs(), cause)
        }
    }

    /// Bir okuma başarılı oldu: bekleyen takılma varsa kurtarma süresi bildirilir.
    public func succeeded() {
        let r: Recovery? = lock.withLock {
            guard let p = pending else { return nil }
            pending = nil
            return Recovery(number: count, ms: Int(Self.nowMs() - p.since), cause: p.cause)
        }
        if let r { onRecovered(r) }
    }

    public func reset() { lock.withLock { count = 0; pending = nil } }
}

/// Önce yardımcı süreç; hiçbiri ısınmamışsa süreç içi yedek (bekçili). Yardımcı takılınca kare atlanır (meşgul).
public struct HelperFirstReader: GameReading.TextReader {
    public let pool: HelperPool
    public let role: HelperPool.Role
    /// Süreç içi yedek (açılışta, yardımcılar ısınana dek).
    public let backup: GameReading.TextReader
    public let stalls: StallCounter

    public init(pool: HelperPool, role: HelperPool.Role, backup: GameReading.TextReader, stalls: StallCounter) {
        self.pool = pool; self.role = role; self.backup = backup; self.stalls = stalls
    }

    public func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double) async throws -> [GameReading.Line] {
        do {
            let lines = try await pool.read(frame, area: area, scale: scale, role: role)
            stalls.succeeded()
            return lines
        } catch HelperOCRReader.HelperError.notWarm {
            // Süreç içi yedeğin takılması bekçi olayıyla sayılır (`OCRFallback.makeReaders`).
            let lines = try await backup.read(frame, area: area, scale: scale)
            stalls.succeeded()
            return lines
        } catch let e as HelperOCRReader.HelperError where e == .timedOut || e == .crashed {
            _ = e
            throw GameReading.WatchdogError.busy
        }
    }
}
