// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

/// Fiş balonunun (ipucu + ok) görünürlük kuralları. Saf: saat dışarıdan verilir, testlerde sahte saatle sınanır.
///
/// - Kullanıcı fişi hiç kullanmadıysa (ilk kurulumdan sonraki ilk açılış) balon hep görünür.
/// - Sonra normalde soluktur; fare prize, fişe ya da balona gelince görünür, çıkınca 1 sn daha görünür kalır.
/// - Fiş takılıp çıkarılınca (tık, sürükleme, Enter) 2 sn görünür.
public struct PlugHintVisibility: Equatable, Sendable {
    /// Soluk hâlin opaklığı. Kullanıcı "sonra yine gizli" istedi: %6 sarı arka planda neredeyse görünmez, dikkat
    /// çekmez; yine de sıfır değil, dikkatle bakan prizin yanında bir şey olduğunu sezer.
    public static let fadedOpacity: Double = 0.06
    /// Fare çıktıktan sonra görünür kalma süresi.
    public static let hoverLinger: TimeInterval = 1
    /// Fiş kullanılınca görünür kalma süresi.
    public static let useFlash: TimeInterval = 2
    /// Görünür olma geçişi; solma biraz daha yavaş.
    public static let fadeIn: TimeInterval = 0.2
    public static let fadeOut: TimeInterval = 0.5
    /// Kalıcı bayrak (ayrı UserDefaults anahtarı; MacSettings'e dokunmaz): kullanıcı fişi en az bir kez kullandı.
    public static let learnedKey = "ninoPlugHintLearned"

    /// Fiş en az bir kez kullanıldı mı (kalıcı).
    public private(set) var learned: Bool
    public private(set) var hovering = false
    /// Bu ana kadar görünür (fare çıkışı ya da fiş kullanımı).
    public private(set) var visibleUntil: Date?

    public init(learned: Bool) { self.learned = learned }

    public mutating func hoverChanged(_ inside: Bool, now: Date) {
        guard inside != hovering else { return }
        hovering = inside
        if !inside { extend(to: now.addingTimeInterval(Self.hoverLinger)) }
    }

    /// Fiş kullanıldı (takıldı ya da çıkarıldı).
    public mutating func plugUsed(now: Date) {
        learned = true
        extend(to: now.addingTimeInterval(Self.useFlash))
    }

    public func isVisible(at now: Date) -> Bool {
        if !learned || hovering { return true }
        if let until = visibleUntil { return now < until }
        return false
    }

    /// Görünürlüğün kendiliğinden değişeceği an (zamanlayıcı için); yoksa nil.
    public func nextChange(after now: Date) -> Date? {
        guard learned, !hovering, let until = visibleUntil, until > now else { return nil }
        return until
    }

    private mutating func extend(to date: Date) {
        if let until = visibleUntil, until > date { return }
        visibleUntil = date
    }
}
