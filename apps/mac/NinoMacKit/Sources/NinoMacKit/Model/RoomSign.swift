// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

/// Oyun odası tabelası: salonda TV'nin üstündeki neon "{AD}'S GAMING ROOM" yazısının kuralları.
/// Görünümden bağımsızdır; bütün girdiler dışarıdan verilir (testler sistem diline/bölgesine bağlı kalmaz).
public enum RoomSign {
    /// Oda adının en uzun hâli (karakter).
    public static let maxNameLength = 16
    /// "Soru soruldu" bayrağının UserDefaults anahtarı (bir kez sorulur; atlanınca da yazılır).
    public static let askedKey = "roomSignAsked"
    /// Arapça kalıbın başı ("... oyun odası"); kalıp çevrilmez.
    public static let arabicPrefix = "غرفة ألعاب"
    /// Latin kalıbın sonu; kalıp çevrilmez, ad "s" ile bitse de aynı kalır.
    public static let latinSuffix = "'S GAMING ROOM"

    /// Arap ülkeleri (Arap Birliği üyeleri) bölge kodları.
    public static let arabRegions: Set<String> = [
        "AE", "BH", "DJ", "DZ", "EG", "IQ", "JO", "KM", "KW", "LB", "LY", "MA", "MR", "OM", "PS", "QA", "SA",
        "SD", "SO", "SY", "TN", "YE",
    ]

    // MARK: Ad

    /// Alana yazılırken: en çok 16 karakter, satır sonu yok (boşluklar korunur, yazarken silinmez).
    public static func limit(_ text: String) -> String {
        let oneLine = text.replacingOccurrences(of: "\n", with: " ")
        return String(oneLine.prefix(maxNameLength))
    }

    /// Gösterilen/kaydedilen ad: baştaki ve sondaki boşluklar atılır, en çok 16 karakter.
    public static func clean(_ text: String) -> String {
        String(limit(text).trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNameLength))
    }

    /// Varsayılan öneri: hesap adının ilk sözcüğü (Mac'te `NSFullUserName()`); yoksa kısa kullanıcı adı.
    public static func defaultName(fullUserName: String, shortUserName: String = "") -> String {
        let first = fullUserName.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""
        return clean(first.isEmpty ? shortUserName : first)
    }

    /// Ad Arapça harfli mi (içinde bir Arapça harf olması yeter).
    public static func isArabicScript(_ name: String) -> Bool {
        name.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF: return true
            default: return false
            }
        }
    }

    /// Tabelanın yazısı ve biçimi.
    public struct Content: Equatable, Sendable {
        public var string: String
        public var arabic: Bool
    }

    /// Tabelada ne yazar. Ad boşsa tabela yoktur.
    /// - Parameter uppercaseLanguage: Büyük harfe çevirirken kullanılan dil ("tr"de i → İ).
    public static func text(name: String, uppercaseLanguage: String) -> Content? {
        let name = clean(name)
        guard !name.isEmpty else { return nil }
        if isArabicScript(name) { return Content(string: "\(arabicPrefix) \(name)", arabic: true) }
        let upper = name.uppercased(with: Locale(identifier: uppercaseLanguage))
        return Content(string: upper + latinSuffix, arabic: false)
    }

    /// Ayarlara göre tabelada ne yazar (kapalıysa ya da ad boşsa nil).
    public static func text(for settings: MacSettings, uppercaseLanguage: String) -> Content? {
        guard settings.roomSign else { return nil }
        return text(name: settings.roomName, uppercaseLanguage: uppercaseLanguage)
    }

    // MARK: Ne zaman sorulur

    /// "Oyun odanın adı ne olsun?" sorusu sorulsun mu: daha önce sorulmadıysa, tabela zaten açık değilse ve
    /// bölge Türkiye ya da bir Arap ülkesiyse, ya da arayüz/sistem dili Arapçaysa.
    public static func shouldAsk(asked: Bool, signOn: Bool, regionCode: String?, systemLanguages: [String],
                                 interfaceLanguage: String) -> Bool {
        guard !asked, !signOn else { return false }
        return isAskedAudience(regionCode: regionCode, systemLanguages: systemLanguages,
                               interfaceLanguage: interfaceLanguage)
    }

    static func isAskedAudience(regionCode: String?, systemLanguages: [String], interfaceLanguage: String) -> Bool {
        let region = regionCode?.uppercased() ?? ""
        if region == "TR" || arabRegions.contains(region) { return true }
        if interfaceLanguage.lowercased() == "ar" { return true }
        if let first = systemLanguages.first, languageCode(first) == "ar" { return true }
        return false
    }

    private static func languageCode(_ identifier: String) -> String {
        String(identifier.prefix { $0 != "-" && $0 != "_" }).lowercased()
    }
}
