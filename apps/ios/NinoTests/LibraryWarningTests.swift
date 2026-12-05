// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoRemotePlay
import XCTest
@testable import Nino

/// "Bu oyun kütüphanede yok" uyarısının kuralı, kütüphane kartıyla uyumu ve PS4 kayıtları.
@MainActor
final class LibraryWarningTests: XCTestCase {
    private let gta6 = GamePack(id: "pool-grand-theft-auto-vi", title: "pool-grand-theft-auto-vi", lineCount: 900)
    private let rdr2 = GamePack(id: "red-dead-redemption-2", title: "Red Dead Redemption 2", lineCount: 500)
    private let eldenRing = LibraryWarning.Game(id: "elden-ring", name: "Elden Ring")

    private func warning(_ game: LibraryWarning.Game?, packs: [GamePack]? = nil, settings: AppSettings = AppSettings(),
                         disabled: [String] = [], setupComplete: Bool = true, online: Bool = false,
                         playingPack: String? = nil, dismissed: Set<String> = []) -> LibraryWarning.Game? {
        let listed = LibraryWarning.listedPacks(packs ?? [gta6, rdr2], settings: settings, disabled: disabled)
        return LibraryWarning.game(game, setupComplete: setupComplete, onlineEngineActive: online,
                                   sourceLanguage: settings.sourceLanguage, listed: listed,
                                   playingPack: playingPack, dismissed: dismissed)
    }

    func testShownForGameOutsideLibrary() {
        XCTAssertEqual(warning(eldenRing), eldenRing)
    }

    func testHiddenForLibraryGames() {
        // Havuz paketinin kimliği ve tanınan adın her yazılışı aynı oyun sayılır.
        for name in ["Grand Theft Auto VI", "GTA 6", "gta6", "pool-gta-6"] {
            XCTAssertNil(warning(LibraryWarning.Game(name)), name)
        }
        XCTAssertNil(warning(LibraryWarning.Game("Red Dead Redemption 2")))
    }

    func testHiddenWhenNotApplicable() {
        XCTAssertNil(warning(nil), "oyun tanınmadı")
        XCTAssertNil(warning(eldenRing, setupComplete: false), "kurulum bitmedi")
        XCTAssertNil(warning(eldenRing, online: true), "çevrimiçi motor anahtarı var")
        XCTAssertNil(warning(eldenRing, dismissed: ["elden-ring"]), "bu oyun için kapatıldı")
        XCTAssertEqual(warning(eldenRing, dismissed: ["gta-6"]), eldenRing, "başka oyunun kapatılması etkilemez")
        var japanese = AppSettings()
        japanese.sourceLanguage = "ja"
        XCTAssertNil(warning(eldenRing, settings: japanese), "kaynak dil İngilizce değil")
        XCTAssertNil(warning(eldenRing, playingPack: "Elden Ring"), "paketi oynanan oyun")
    }

    func testGameOutsideListWarnsWhenPacksInactive() {
        var off = AppSettings()
        off.gamePacks = false
        XCTAssertEqual(warning(LibraryWarning.Game("GTA 6"), settings: off)?.id, "gta-6", "paketler kapalıysa liste boş")
        var dutch = AppSettings()
        dutch.targetLanguage = "nl"
        XCTAssertNotNil(warning(LibraryWarning.Game("Red Dead Redemption 2"), settings: dutch), "dilin paketi yok")
        XCTAssertNotNil(warning(LibraryWarning.Game("Red Dead Redemption 2"), disabled: [rdr2.id]), "paket kapatıldı")
    }

    /// Kartta görünen her oyun, aynı ayarlarda uyarıyı hiç açmaz.
    func testCardListAndWarningAgree() {
        let packs = [gta6, rdr2, GamePack(id: "elden-ring", title: "Elden Ring", lineCount: 10),
                     GamePack(id: "gta-v", title: "GTA 5", lineCount: 10)]
        let targets = ["tr", "ar", "nl", "ja"]
        for target in targets {
            for packsOn in [true, false] {
                for disabled in [[], ["elden-ring"], [rdr2.id, gta6.id]] {
                    var s = AppSettings()
                    s.targetLanguage = target
                    s.gamePacks = packsOn
                    let listed = LibraryWarning.listedPacks(packs, settings: s, disabled: disabled)
                    for pack in listed {
                        for name in [pack.title, pack.id] {
                            XCTAssertNil(warning(LibraryWarning.Game(name), packs: packs, settings: s, disabled: disabled),
                                         "\(target) \(packsOn) \(disabled) \(name)")
                        }
                    }
                    if !s.packsActive { XCTAssertTrue(listed.isEmpty) }
                }
            }
        }
    }

    func testListedPacksAreUniquePerGame() {
        let dup = GamePack(id: "pool-gta-6", title: "GTA 6", lineCount: 1)
        XCTAssertEqual(LibraryWarning.listedPacks([gta6, dup, rdr2], settings: AppSettings(), disabled: []).map(\.id),
                       [gta6.id, rdr2.id])
    }

    func testConsoleReportedGame() {
        XCTAssertEqual(LibraryWarning.consoleGame(name: "Elden Ring", titleID: "PPSA04609")?.id, "elden-ring")
        XCTAssertEqual(LibraryWarning.consoleGame(name: "Grand Theft Auto V", titleID: "CUSA00419")?.id, "gta-v")
        XCTAssertNil(LibraryWarning.consoleGame(name: "Home", titleID: "NPXS40000_X"), "sistem uygulaması")
        XCTAssertNil(LibraryWarning.consoleGame(name: "  ", titleID: nil))
        XCTAssertNil(LibraryWarning.consoleGame(name: nil, titleID: "PPSA04609"))
        XCTAssertEqual(LibraryWarning.consoleGame(name: "Elden\u{0}Ring", titleID: nil)?.name, "Elden Ring")
    }

    func testModelShowsAndRemembersDismissal() async {
        let suite = "nino-library-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let folders = AppFolders(support: FileManager.default.temporaryDirectory, logs: FileManager.default.temporaryDirectory)
        let model = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        model.setConsoleGame(eldenRing)
        XCTAssertNil(model.libraryWarningGame, "çeviri sürmüyor")
        model.dismissLibraryWarning(gameID: "elden-ring")
        XCTAssertEqual(defaults.stringArray(forKey: Keys.dismissedLibraryWarnings), ["elden-ring"])
        let again = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        XCTAssertEqual(again.dismissedLibraryWarnings, ["elden-ring"])
    }

    // MARK: PS4

    func testOldConsoleRecordIsPS5() throws {
        let json = #"{"host":"192.168.1.103","name":"PS5-002","registKey":"MWEyYjNjNGQAAAAAAAAAAA==","morning":"AAECAwQFBgcICQoLDA0ODw=="}"#
        let c = try JSONDecoder().decode(PairedConsole.self, from: Data(json.utf8))
        XCTAssertTrue(c.isPS5)
        XCTAssertEqual(c.target, Consoles.ps5Target)
        let r = try XCTUnwrap(Consoles.registered(c))
        XCTAssertTrue(r.isPS5)
        XCTAssertEqual(r.target, Consoles.ps5Target)
    }

    func testPS4RecordRoundTrips() throws {
        let ps4Target = ConsoleInfo.defaultTarget(isPS5: false)
        let c = PairedConsole(host: "192.168.1.20", name: "PS4-123", registKey: Data(count: 16), morning: Data(count: 16),
                              isPS5: false, target: ps4Target)
        let back = try JSONDecoder().decode(PairedConsole.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(back, c)
        let r = try XCTUnwrap(Consoles.registered(back))
        XCTAssertFalse(r.isPS5)
        XCTAssertEqual(r.target, ps4Target)
        XCTAssertEqual(PairedConsole(host: "h", name: "n", registKey: Data(), morning: Data(), isPS5: false).target, ps4Target)
    }

    func testDiscoveryListsPS5First() {
        let ps4 = ConsoleInfo(name: "A PS4", address: "192.168.1.5", isPS5: false)
        let ps5 = ConsoleInfo(name: "Z PS5", address: "192.168.1.9", isPS5: true)
        XCTAssertEqual(Consoles.ordered([ps4, ps5]).map(\.name), ["Z PS5", "A PS4"])
        XCTAssertEqual(Consoles.ordered([ps5, ps4]).map(\.name), ["Z PS5", "A PS4"])
    }
}
