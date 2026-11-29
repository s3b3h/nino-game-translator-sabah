// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import XCTest
@testable import NinoMacKit

/// Oyun paketleri çeviri diline göre: Türkçe eskisi gibi `packs/`, Arapça `packs/ar/`; başka dilde paket yok.
@MainActor
final class PackLanguageTests: XCTestCase {
    func testPackLanguages() {
        XCTAssertEqual(LiveEngine.packLanguage("tr"), "tr")
        XCTAssertEqual(LiveEngine.packLanguage("ar"), "ar")
        XCTAssertNil(LiveEngine.packLanguage("de"))
        var s = MacSettings()
        s.targetLanguage = "ar"
        XCTAssertTrue(LiveEngine.packsEnabled(s))
        s.targetLanguage = "de"
        XCTAssertFalse(LiveEngine.packsEnabled(s))
        s.targetLanguage = "tr"
        s.gamePacks = false
        XCTAssertFalse(LiveEngine.packsEnabled(s))
    }

    func testFoldersKeepTurkishWhereItWas() {
        let folder = DataFolder(support: URL(fileURLWithPath: "/tmp/nino"), logs: URL(fileURLWithPath: "/tmp/nino-log"))
        XCTAssertEqual(LiveEngine.packsDirectory(folder, language: "tr"), folder.packsFolder)
        XCTAssertEqual(LiveEngine.packsDirectory(folder, language: "ar").path, folder.packsFolder.path + "/ar")
        XCTAssertEqual(LiveEngine.packsStatusFile(folder, language: "tr").lastPathComponent, "packs-remote.json")
        XCTAssertEqual(LiveEngine.packsStatusFile(folder, language: "ar").lastPathComponent, "packs-remote-ar.json")
    }

    /// Arapça seçiliyken Türkçe paketler kütüphaneye girmez; Arapça paket satırı çevirir.
    func testArabicLibraryReadsOnlyArabicPacks() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nino-packlang-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let folder = DataFolder(support: root, logs: root)
        let key = LineKey.hex(try XCTUnwrap(LineKey.key("Stay low!")))
        func write(_ lang: String, _ text: String) throws {
            let dir = LiveEngine.packsDirectory(folder, language: lang)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let pack: [String: Any] = ["format": 1, "id": "pool-oyun", "title": "Oyun", "lang": lang, "entries": [key: text]]
            try JSONSerialization.data(withJSONObject: pack).write(to: dir.appendingPathComponent("pool-oyun.json"))
        }
        try write("tr", "Eğil!")
        try write("ar", "انخفض!")
        let tr = LegacyLibrary(directories: [LiveEngine.packsDirectory(folder, language: "tr")])
        let ar = LegacyLibrary(directories: [LiveEngine.packsDirectory(folder, language: "ar")])
        XCTAssertEqual(tr.exact("Stay low!")?.text, "Eğil!") // `ar/` alt klasörü Türkçeye karışmaz
        XCTAssertEqual(ar.exact("Stay low!")?.text, "انخفض!")

        let translator = Translator(chain: ProviderChain(providers: []))
        let lt = LibraryTranslator(translator: translator, library: ar, sourceLanguage: "en", targetLanguage: "ar",
                                   packsLanguage: try XCTUnwrap(LiveEngine.packLanguage("ar")))
        let r = await lt.translate("Stay low!")
        XCTAssertEqual(r.text, "انخفض!")
    }
}
