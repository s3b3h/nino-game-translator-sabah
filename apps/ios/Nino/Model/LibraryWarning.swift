// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import NinoCore

/// Nino kütüphanesi ve "Bu oyun kütüphanede yok" uyarısının kuralı (Mac `TranslationNudgeRules.keySuggestionGame`).
/// Kütüphanedeki oyunlar ücretsiz çevrilir; başka bir oyun tanınınca, çevrimiçi motor anahtarı yoksa ana ekranda
/// küçük, kapatılabilir bir uyarı çıkar. Yalnız uyarıdır: anahtarsız çeviri (cihaz içi) olduğu gibi sürer.
/// Ayarlar › Çeviri'deki kütüphane kartı da listesini buradan alır; kartta görünen oyun uyarıyı hiç açmaz.
enum LibraryWarning {
    /// Tanınan oyun: asıl kimlik (`GameIDs`) ve görünen ad.
    struct Game: Equatable, Sendable {
        let id: String
        let name: String

        init(id: String, name: String) {
            self.id = id
            self.name = name
        }

        /// Ad ya da kimlikten (`Grand Theft Auto VI`, `pool-gta-6`); boşsa nil.
        init?(_ nameOrID: String) {
            let clean = LibraryWarning.cleanName(nameOrID)
            guard !clean.isEmpty else { return nil }
            id = GameIDs.id(clean) ?? clean
            name = GameIDs.displayName(clean)
        }
    }

    /// Kütüphane kartında listelenen paketler: paketler etkinse (kaynak İngilizce, çeviri dilinin paketi var, oyun
    /// paketleri açık) kapatılmamış paketler; aynı oyun bir kez.
    static func listedPacks(_ packs: [GamePack], settings: AppSettings, disabled: [String]) -> [GamePack] {
        guard settings.packsActive else { return [] }
        var out: [GamePack] = []
        for p in packs where !disabled.contains(p.id) {
            if !out.contains(where: { same(packName($0), packName(p)) }) { out.append(p) }
        }
        return out
    }

    /// Paketin oyun adı: havuz paketleri kimlikle gelir ("pool-grand-theft-auto-vi" → "grand-theft-auto-vi").
    static func packName(_ pack: GamePack) -> String {
        stripPool(pack.title)
    }

    /// Oyun listelenen bir pakette mi (kimlik, ad ya da paket kimliği aynı oyunu gösteriyorsa).
    static func isListed(_ game: Game, in listed: [GamePack]) -> Bool {
        listed.contains { p in
            let names = [packName(p), p.title, stripPool(p.id)]
            return names.contains { same($0, game.id) || same($0, game.name) }
        }
    }

    /// Ana ekrandaki uyarının oyunu (gösterilmeyecekse nil): kurulum bitti, çevrimiçi motor anahtarı yok, kaynak dil
    /// İngilizce, oyun tanındı, kütüphanede değil (paketi oynanan oyun da sayılmaz) ve bu oyun için kapatılmadı.
    static func game(_ game: Game?, setupComplete: Bool, onlineEngineActive: Bool, sourceLanguage: String,
                     listed: [GamePack], playingPack: String?, dismissed: Set<String>) -> Game? {
        guard setupComplete, !onlineEngineActive, sourceLanguage == "en", let game,
              !dismissed.contains(game.id), !isListed(game, in: listed) else { return nil }
        if let playingPack, [stripPool(playingPack), playingPack].contains(where: { same($0, game.id) || same($0, game.name) }) {
            return nil
        }
        return game
    }

    /// Konsolun keşif cevabındaki uygulama (Mac `GameTracker.consoleReported`): boş ad yok sayılır; kimlik verildiyse ve
    /// oyun biçiminde değilse (ana ekran, sistem uygulaması) oyun yok sayılır.
    static func consoleGame(name: String?, titleID: String?) -> Game? {
        let id = titleID?.trimmingCharacters(in: .whitespaces).uppercased()
        if let id, !id.isEmpty, !isGameTitleID(id) { return nil }
        return name.flatMap(Game.init)
    }

    /// PS5/PS4 oyun kimliği: dört büyük harf ve beş rakam (ör. PPSA01234, CUSA00419).
    static func isGameTitleID(_ id: String) -> Bool {
        id.range(of: #"^[A-Z]{4}[0-9]{5}(_00)?$"#, options: .regularExpression) != nil
    }

    static func cleanName(_ raw: String) -> String {
        let spaced = String(raw.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : Character($0) })
        return String(spaced.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
    }

    private static func stripPool(_ s: String) -> String { s.hasPrefix("pool-") ? String(s.dropFirst(5)) : s }

    private static func same(_ a: String, _ b: String) -> Bool { GameIDs.sameGame(a, b) }
}
