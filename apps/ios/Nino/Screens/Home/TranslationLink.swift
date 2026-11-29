// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Alt şeritteki çeviri bağlantısı (Mac'teki gibi): "Çeviri" + kalın değer + ok. Değer, ilk uyan: paketi oynanan oyun
/// ("Nino · <oyun> etkin"), kullanıcının kendi motoru, yalnız "Nino". Nino'nun kendi çevirisi marka adıyla yazılır.
struct TranslationLink: View {
    @EnvironmentObject private var model: AppModel
    let action: () -> Void

    var body: some View {
        let value = Self.value(game: Self.activeGame(model), engine: model.onlineEngineActive ? model.settings.onlineEngine : nil)
        Button(action: action) {
            HStack(spacing: 5) {
                Text(L("home.translation.label"))
                    .foregroundStyle(HomeStyle.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Text(verbatim: value)
                    .fontWeight(.semibold)
                    .foregroundStyle(HomeStyle.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(HomeStyle.secondary)
                    .padding(.leading, 1)
            }
            .font(.system(size: 14))
            .frame(minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// Paketi o an kullanılan oyun: çeviri sürüyor, paketler açık ve oyunun paketi kapatılmamış.
    @MainActor static func activeGame(_ model: AppModel) -> String? {
        #if DEBUG
        // Ekran görüntüsü: NINO_SCREENSHOT_PACK=pool-grand-theft-auto-vi ile şeritte oynanan oyun görünür.
        if let pack = ProcessInfo.processInfo.environment["NINO_SCREENSHOT_PACK"] { return pack }
        #endif
        guard model.isRunning, !model.isDemo, model.settings.packsActive, let title = model.playingPack, !title.isEmpty
        else { return nil }
        if let pack = model.packs.packs.first(where: { $0.title == title }), model.disabledPacks.contains(pack.id) {
            return nil
        }
        return title
    }

    /// Mac `HomeStatus.translationValue` sırası. Paketler yalnız Türkçede açık olduğundan oyun motordan önce gelir.
    static func value(game: String?, engine: TranslationEngine?) -> String {
        if let game { return L("home.translation.pack", gameName(game)) }
        if let engine { return TranslationEngines.displayName(engine) }
        return "Nino"
    }

    /// Dar yer için kısaltma: "Grand Theft Auto VI" → "GTA VI" (sayı ve Roma rakamı kalır). Tek sözcükse aynısı.
    static func shortGameName(_ name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        guard words.count >= 3 else { return name }
        let roman: Set<String> = ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]
        var letters = "", tail: [String] = []
        for w in words {
            if roman.contains(w) || w.allSatisfy(\.isNumber) { tail.append(w) } else if let c = w.first { letters.append(c.uppercased()) }
        }
        return ([letters] + tail).joined(separator: " ")
    }

    /// Kütüphanede adı olmayan paketler (havuz) kimlikle gelir: "pool-grand-theft-auto-vi" → "Grand Theft Auto VI".
    static func gameName(_ title: String) -> String {
        let looksLikeID = !title.contains(" ") && title.contains("-") && title == title.lowercased()
        guard looksLikeID else { return title }
        var words = title.split(separator: "-").map(String.init)
        if words.first == "pool" { words.removeFirst() }
        let roman: Set<String> = ["ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x", "xi", "xii"]
        let small: Set<String> = ["of", "the", "and", "a", "an", "in", "on", "to", "for"]
        let out = words.enumerated().map { i, w -> String in
            if roman.contains(w) { return w.uppercased() }
            if i > 0, small.contains(w) { return w }
            return w.prefix(1).uppercased() + w.dropFirst()
        }
        return out.isEmpty ? title : out.joined(separator: " ")
    }
}
