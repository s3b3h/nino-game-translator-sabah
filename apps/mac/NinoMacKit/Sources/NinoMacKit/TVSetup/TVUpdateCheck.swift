// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

// "Güncellemeleri Denetle" (Hakkında, alt şerit) eşli TV'deki Nino'ya da bakar. Denetim yalnız okur: sürüm, TV'ye
// bağlı Nino'nun bildirdiğinden, kayıtlı sürümden ya da son kart denetiminden gelir; paket sürümü uygulamanın içindeki
// `tv-app` paketlerinden (TVAppPackages). Kurulum yalnız kullanıcı "Yeni Sürümü Kur"a basınca başlar (mevcut akış).

/// Eşli TV'deki Nino'nun güncelleme durumu.
public enum TVUpdateStatus: Equatable, Sendable {
    /// Eşli TV yok ya da bu marka için paket yok: satır gösterilmez.
    case none
    case checking
    case upToDate(version: String)
    /// TV'deki sürüm eski (`installed` boşsa okunamadı). `legacy`: eski kimlikli uygulama.
    case outdated(installed: String, bundled: String, legacy: Bool)
    /// TV kapalı ya da ağda bulunamadı.
    case unreachable
    /// TV açık ama Nino açık değil; sürüm bilinmiyor.
    case appClosed
    /// "Yeni Sürümü Kur"a basıldı; ilerleme TV uygulaması kartından (`TVAppCardView.card`) okunur.
    case installing

    /// Okunan bilgilerden karar (saf; testlerde doğrudan).
    /// - Parameters:
    ///   - connected: Şu an Mac'e bağlı TV uygulamalarının bildirdiği sürümler (bildirmeyen eski uygulama nil).
    ///   - known: TV açıksa bilinen sürüm (kayıt ya da son kart denetimi).
    static func decide(paired: Bool, bundled: String?, connected: [String?], known: String?, legacyCard: String?,
                       tvOn: Bool) -> TVUpdateStatus {
        guard paired, let bundled else { return .none }
        if let legacyCard { return .outdated(installed: legacyCard, bundled: bundled, legacy: true) }
        if !connected.isEmpty {
            let versions = connected.compactMap { $0 }.filter { !$0.isEmpty }
            guard let newest = versions.max(by: { TVVersion($0) < TVVersion($1) }) else {
                return .outdated(installed: "", bundled: bundled, legacy: false)
            }
            return TVVersion.isCurrent(newest, bundled: bundled)
                ? .upToDate(version: newest) : .outdated(installed: newest, bundled: bundled, legacy: false)
        }
        guard tvOn else { return .unreachable }
        guard let known, !known.isEmpty else { return .appClosed }
        return TVVersion.isCurrent(known, bundled: bundled)
            ? .upToDate(version: known) : .outdated(installed: known, bundled: bundled, legacy: false)
    }

    /// Kurulum başladıktan sonra kartın hâline göre gösterilecek durum: bitince güncel, sürerken `installing`.
    public func resolved(card: TVAppCard) -> TVUpdateStatus {
        guard self == .installing else { return self }
        if case let .ready(version, _) = card { return .upToDate(version: version) }
        return .installing
    }

    /// TV satırı "her şey güncel" sayılır mı (satır yoksa da evet).
    public var isCurrentOrAbsent: Bool {
        switch self {
        case .none, .upToDate: return true
        default: return false
        }
    }
}

extension TVSetupController {
    /// TV'nin açık olduğunu anlamak için yoklanan uçlar (LG SSAP, Samsung uzaktan kumanda, Android ADB/Cast).
    static func wakePorts(_ brand: PairedTV.Brand) -> [UInt16] {
        switch brand {
        case .lg: return [3001, 3000]
        case .samsung: return [8001, 8002]
        case .androidTV: return [5555, 8008, 8009]
        }
    }

    /// Yalnız okuyan denetim: hiçbir şey kurmaz.
    public func tvUpdateStatus() async -> TVUpdateStatus {
        guard let tv = savedTV() else { return .none }
        let bundled = env.packages.package(for: tv.brand)?.version
        guard bundled != nil else { return .none }
        let connected = await env.server.connectedTVApps()
        var legacy: String?
        var cardVersion: String?
        switch state?.setup.tvApp {
        case let .legacyApp(version)?: legacy = version
        case let .ready(version, _)?: cardVersion = version
        default: break
        }
        var tvOn = false
        if connected.isEmpty, legacy == nil, !tv.host.isEmpty {
            let ports = env.ports
            let host = tv.host
            tvOn = await withTaskGroup(of: Bool.self) { group in
                for port in Self.wakePorts(tv.brand) {
                    group.addTask { await ports.isOpen(host: host, port: port, timeout: 2) }
                }
                for await open in group where open { group.cancelAll(); return true }
                return false
            }
        }
        let recorded = tv.brand == .androidTV ? ((try? env.records.tvAppVersion()) ?? nil) : nil
        return TVUpdateStatus.decide(paired: true, bundled: bundled, connected: connected,
                                     known: cardVersion ?? recorded, legacyCard: legacy, tvOn: tvOn)
    }
}

public extension AppState {
    /// Gösterilecek TV durumu: kurulum bittiyse güncel.
    var tvUpdateShown: TVUpdateStatus { tvUpdate.resolved(card: TVAppCardView.card(self)) }

    /// "Yeni Sürümü Kur": Ayarlar › Bağlantı › Televizyon'daki kurulum akışı (eski kimlikli uygulamada
    /// `upgradeLegacyTVApp`, değilse `installTVApp`: zorla yeniden denetim, eskiyse kurar).
    func installTVUpdate() {
        guard case let .outdated(_, _, legacy) = tvUpdate else { return }
        tvUpdate = .installing
        if legacy { upgradeLegacyTVApp() } else { installTVApp(passphrase: nil) }
    }
}
