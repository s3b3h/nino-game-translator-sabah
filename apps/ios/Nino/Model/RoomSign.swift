// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

/// Ana ekrandaki oyun odası tabelasının kuralları (tarif: notlar › oyun-odasi-tabelasi.md).
enum RoomSign {
    /// Oda adının en uzun hâli.
    static let maxNameLength = 16

    /// Arap dünyasının bölgeleri (bölge kodu bunlardan biriyse ad sorulur).
    static let arabicRegions: Set<String> = [
        "SA", "AE", "EG", "QA", "KW", "BH", "OM", "JO", "LB", "SY", "IQ", "YE", "PS", "LY", "TN", "DZ", "MA", "SD", "MR",
    ]

    /// Ad yalnız bölge TR ya da arayüz/bölge Arapça olduğunda sorulur.
    static func shouldAsk(region: String?, languages: [String]) -> Bool {
        let r = (region ?? "").uppercased()
        if r == "TR" || arabicRegions.contains(r) { return true }
        return languages.contains { $0.lowercased().hasPrefix("ar") }
    }

    /// Boşlukları kırpar, en çok 16 karakter.
    static func cleaned(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNameLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Ad Arap harfliyse tabela Arapça biçimde yazılır (arayüz dili ne olursa olsun).
    static func isArabic(_ name: String) -> Bool { TextDirection.isArabic(name) }

    /// Tabelada yazan metin: Latin "YUNUS'S GAMING ROOM", Arapça "غرفة ألعاب أحمد".
    /// Kesme işareti her zaman "'S" (ad "s" ile bitse de).
    static func text(for name: String, turkish: Bool) -> String {
        let n = cleaned(name)
        guard !n.isEmpty else { return "" }
        if isArabic(n) { return "غرفة ألعاب \(n)" }
        let upper = n.uppercased(with: Locale(identifier: turkish ? "tr_TR" : "en_US_POSIX"))
        return "\(upper)'S GAMING ROOM"
    }

    /// Varsayılan öneri: cihaz adının ilk sözcüğü ("Yunus’un iPhone'u" → "Yunus"). Genel ad ("iPhone") öneri olmaz.
    static func suggestedName(deviceName: String) -> String {
        var first = deviceName.split(whereSeparator: { $0 == " " }).first.map(String.init) ?? ""
        // "Yunus’un" / "Yunus's" → "Yunus"
        for mark in ["’", "'"] {
            if let i = first.firstIndex(where: { String($0) == mark }) { first = String(first[..<i]) }
        }
        let generic = ["iphone", "ipad", "ipod", "my", "iphone’u", "ipad’i"]
        if generic.contains(first.lowercased()) { return "" }
        return cleaned(first)
    }
}
