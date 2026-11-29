// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import NinoCore

/// Okuyucuyu sarar ve macOS'in yazıyı hiç okuyamadığını fark eder (ana-ekran.md §8.2 madde 4: "macOS ekrandaki yazıyı
/// okuyamıyor"). Art arda `threshold` okuma hata verirse (bekçinin "meşgul" / "takıldı" hataları sayılmaz) uyarı açılır;
/// bir okuma başarılı olunca kapanır. Çoğu zaman sebep dolu disktir: Vision boş alan olmadan model açamıyor.
public final class ReadingWatch: GameReading.TextReader, @unchecked Sendable {
    /// Yardımcı süreç art arda 3 hatada yeniden açılır (`HelperPool`); uyarı yalnız iki yardımcı da yenilendikten sonra
    /// hâlâ okunamıyorsa açılır (29 Kasım: tek bozuk yardımcı yüzünden "okunamıyor" uyarısı çıktı ve okuma durdu).
    public static let defaultThreshold = 12

    private let base: GameReading.TextReader
    private let threshold: Int
    private let onChange: @Sendable (Bool) -> Void
    private let onText: (@Sendable () -> Void)?
    private var lastTextReport: UInt64 = 0
    private let lock = NSLock()
    private var failures = 0
    private var failing = false
    /// Hata dizisinin başladığı an (ms).
    private var firstFailureAt: UInt64?
    /// Uyarı açılmadan önce okumanın en az bu kadar süre hiç olmaması gerekir (disk doluysa beklenmez).
    private let minFailingMs: UInt64
    private let now: @Sendable () -> UInt64
    private let freeDisk: @Sendable () -> Double?
    private let onFirstError: (@Sendable (Error) -> Void)?

    /// Uyarı için gereken süre. 29 Kasım 03:22: macOS'in yazı tanıması bütün süreçlerde ~35 sn hata verdi ve kendiliğinden
    /// düzeldi; uyarı boşuna çıktı. Kısa aksaklıkta okuma sessizce yeniden denenir.
    public static let defaultMinFailingMs: UInt64 = 60_000
    /// Bu kadar boş alanın altında uyarı beklemeden açılır (Vision dolu diskte model açamaz).
    public static let lowDiskGB = 10.0

    /// `onText`: okuma boş olmayan metin döndürdü (saniyede en çok bir kez çağrılır).
    /// `onFirstError`: bir hata dizisinin ilk hatası (günlük; dizi bitene dek bir kez).
    public init(base: GameReading.TextReader, threshold: Int = ReadingWatch.defaultThreshold,
                minFailingMs: UInt64 = ReadingWatch.defaultMinFailingMs,
                now: @escaping @Sendable () -> UInt64 = { DispatchTime.now().uptimeNanoseconds / 1_000_000 },
                freeDisk: @escaping @Sendable () -> Double? = { ReadingWatch.freeDiskGB() },
                onText: (@Sendable () -> Void)? = nil, onFirstError: (@Sendable (Error) -> Void)? = nil,
                onChange: @escaping @Sendable (Bool) -> Void) {
        self.base = base
        self.onText = onText
        self.threshold = max(1, threshold)
        self.minFailingMs = minFailingMs
        self.now = now
        self.freeDisk = freeDisk
        self.onFirstError = onFirstError
        self.onChange = onChange
    }

    public var isFailing: Bool { lock.withLock { failing } }

    public func read(_ frame: GameReading.Frame, area: GameReading.Box, scale: Double) async throws -> [GameReading.Line] {
        do {
            let lines = try await base.read(frame, area: area, scale: scale)
            note(success: true)
            if let onText, lines.contains(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }) {
                let now = DispatchTime.now().uptimeNanoseconds
                let due: Bool = lock.withLock {
                    guard now - lastTextReport >= 1_000_000_000 else { return false }
                    lastTextReport = now
                    return true
                }
                if due { onText() }
            }
            return lines
        } catch let e as GameReading.WatchdogError {
            throw e
        } catch let e as HelperOCRReader.HelperError where Self.isHelperHiccup(e) {
            // Yedek OCR süreci ısınıyor ya da yeniden açılıyor: macOS'in okuyamadığı anlamına gelmez. Kare "meşgul"
            // diye atlanır; boş okuma sayılsaydı ekrandaki altyazı yanlışlıkla kalkardı.
            _ = e
            throw GameReading.WatchdogError.busy
        } catch {
            note(success: false, error: error)
            throw error
        }
    }

    static func isHelperHiccup(_ e: HelperOCRReader.HelperError) -> Bool {
        switch e {
        case .notWarm, .timedOut, .crashed: return true
        case .gaveUp, .badImage, .failed: return false
        }
    }

    private func note(success: Bool, error: Error? = nil) {
        let t = success ? 0 : now()
        var first = false
        let (changed, needsDisk): (Bool?, Bool) = lock.withLock {
            if success {
                failures = 0
                firstFailureAt = nil
                guard failing else { return (nil, false) }
                failing = false
                return (false, false)
            }
            failures += 1
            if firstFailureAt == nil { firstFailureAt = t; first = true }
            guard !failing, failures >= threshold else { return (nil, false) }
            if t - (firstFailureAt ?? t) >= minFailingMs { failing = true; return (true, false) }
            return (nil, true)
        }
        if first, let error { onFirstError?(error) }
        if let changed { onChange(changed); return }
        // Süre dolmadı: disk doluysa beklemeden uyarılır (seyrek ölçülür: eşiğin katlarında).
        if needsDisk, (failures % threshold) == 0, let free = freeDisk(), free < Self.lowDiskGB {
            let open: Bool = lock.withLock {
                guard !failing, failures > 0 else { return false }
                failing = true
                return true
            }
            if open { onChange(true) }
        }
    }

    /// Ev klasörünün diskindeki boş alan (GB, önemli kullanım için; ölçülemezse nil).
    public static func freeDiskGB(at url: URL = URL(fileURLWithPath: NSHomeDirectory())) -> Double? {
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let bytes = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return Double(bytes) / 1_000_000_000
    }
}
