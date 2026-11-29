// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

/// Sunucunun güncelleme bilgisi (`/v1/config` → `update`):
/// `{ "ios": { "min", "latest", "url", "notes": { "tr": …, "ar": … }, "size" }, "tv": { "min", "latest" } }`.
/// `notes` dil başına metin (satırlar ayrı madde) ya da madde listesi; `size` bayt (ya da `sizeMB`).
/// TV için marka anahtarları da olabilir: `androidtv`, `lg`, `samsung` (yoksa `tv`).
struct UpdateConfig: Equatable {
    struct Entry: Equatable {
        var min: String?
        var latest: String?
        var url: URL?
        var notes: [String: [String]] = [:]
        var sizeMB: Double?
    }

    var ios: Entry?
    var tv: Entry?
    var tvBrands: [String: Entry] = [:]

    init(ios: Entry? = nil, tv: Entry? = nil, tvBrands: [String: Entry] = [:]) {
        self.ios = ios
        self.tv = tv
        self.tvBrands = tvBrands
    }

    /// `update` nesnesinden (bilinmeyen alanlar yok sayılır).
    init?(json: Any?) {
        guard let o = json as? [String: Any] else { return nil }
        ios = Self.entry(o["ios"])
        tv = Self.entry(o["tv"])
        for key in ["androidtv", "lg", "samsung"] { if let e = Self.entry(o[key]) { tvBrands[key] = e } }
        if ios == nil, tv == nil, tvBrands.isEmpty { return nil }
    }

    static func entry(_ raw: Any?) -> Entry? {
        guard let o = raw as? [String: Any] else { return nil }
        var e = Entry()
        e.min = Self.version(o["min"])
        e.latest = Self.version(o["latest"])
        if let s = o["url"] as? String, let u = URL(string: s), ["https", "itms-apps", "itms-beta"].contains(u.scheme ?? "") { e.url = u }
        if let notes = o["notes"] as? [String: Any] {
            for (lang, value) in notes {
                let lines: [String]
                if let s = value as? String {
                    lines = s.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                } else {
                    lines = (value as? [Any])?.compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespaces) } ?? []
                }
                let clean = lines.map { $0.hasPrefix("- ") || $0.hasPrefix("• ") ? String($0.dropFirst(2)) : $0 }.filter { !$0.isEmpty }
                if !clean.isEmpty { e.notes[lang.lowercased()] = Array(clean.prefix(3)) }
            }
        }
        if let mb = o["sizeMB"] as? Double { e.sizeMB = mb } else if let n = o["size"] as? Double, n > 0 {
            e.sizeMB = n > 10_000 ? n / 1_048_576 : n
        }
        guard e.min != nil || e.latest != nil else { return nil }
        return e
    }

    private static func version(_ raw: Any?) -> String? {
        guard let s = (raw as? String)?.trimmingCharacters(in: .whitespaces), s.first?.isNumber == true, s.count <= 24 else { return nil }
        return s
    }

    /// TV markası için geçerli kayıt (marka kaydı önce).
    func tvEntry(brand: String?) -> Entry? { brand.flatMap { tvBrands[$0] } ?? tv }
}

/// Uygulamanın güncelleme durumu.
enum AppUpdateState: Equatable {
    case none
    /// min ≤ sürüm < latest: kart.
    case optional(UpdateNotice)
    /// sürüm < min: kapatılamayan ekran; çeviri, TV ve PS5 başlamaz.
    case required(UpdateNotice)

    var notice: UpdateNotice? {
        switch self {
        case .none: nil
        case let .optional(n), let .required(n): n
        }
    }
}

struct UpdateNotice: Equatable {
    var latest: String
    var url: URL
    var notes: [String]
    var sizeMB: Double?
}

enum AppUpdate {
    /// App Store sayfası (sunucu adres vermezse).
    static let storeURL = URL(string: "https://apps.apple.com/app/id6834953175")!

    /// Karar: sürüm min'in altındaysa zorunlu, latest'in altındaysa isteğe bağlı. Bilgi yoksa serbest.
    static func evaluate(_ config: UpdateConfig?, version: String, language: String) -> AppUpdateState {
        guard let e = config?.ios, !version.isEmpty else { return .none }
        let latest = e.latest ?? e.min ?? version
        let notes = e.notes[language.lowercased()] ?? e.notes["en"] ?? []
        let notice = UpdateNotice(latest: latest, url: e.url ?? storeURL, notes: notes, sizeMB: e.sizeMB)
        if let min = e.min, VersionOrder.isNewer(min, than: version) { return .required(notice) }
        if VersionOrder.isNewer(latest, than: version) { return .optional(notice) }
        return .none
    }

    /// TV'deki uygulama en düşük sürümün altında mı (sürüm bilinmiyorsa hayır).
    static func tvBelowMinimum(_ config: UpdateConfig?, brand: String?, tvVersion: String?) -> Bool {
        guard let tvVersion, let min = config?.tvEntry(brand: brand)?.min else { return false }
        return VersionOrder.isNewer(min, than: tvVersion)
    }

    /// Boyut yazısı (ör. "45 MB"; 10'un altında bir ondalık).
    static func sizeText(_ mb: Double?) -> String? {
        guard let mb, mb > 0 else { return nil }
        return mb < 10 ? String(format: "%.1f MB", mb) : "\(Int(mb.rounded())) MB"
    }

    // MARK: Sunucu ve son bilinen değer

    static let cacheKey = "updateConfig"

    /// `/v1/config` yanıtının uygulamanın kullandığı kısmı: ham `update` alanı ve toplam indirme sayısı.
    struct ConfigResponse: Equatable {
        var update: Data?
        var downloads: Int?
    }

    /// `/v1/config` okunur. Ağ yoksa ya da cevap bozuksa nil (son bilinen kullanılır).
    static func fetch(timeout: TimeInterval = 10) async -> ConfigResponse? {
        guard let base = NinoServer.base else { return nil }
        var r = URLRequest(url: base.appendingPathComponent("v1/config"), timeoutInterval: timeout)
        r.setValue("nino-ios/\(AppInfo.version) (ios)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: r),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return parse(data)
    }

    /// `update` geçerliyse ham hâli, `downloads` pozitif tamsayıysa sayı alınır (ikisi de yoksa nil).
    static func parse(_ data: Data) -> ConfigResponse? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var out = ConfigResponse()
        if let update = json["update"], UpdateConfig(json: update) != nil {
            out.update = try? JSONSerialization.data(withJSONObject: update)
        }
        if let n = json["downloads"] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
           let i = n as? Int, i > 0 {
            out.downloads = i
        }
        return out.update == nil && out.downloads == nil ? nil : out
    }

    static func cached(_ defaults: UserDefaults) -> UpdateConfig? {
        guard let data = defaults.data(forKey: cacheKey) else { return nil }
        return UpdateConfig(json: try? JSONSerialization.jsonObject(with: data))
    }
}
