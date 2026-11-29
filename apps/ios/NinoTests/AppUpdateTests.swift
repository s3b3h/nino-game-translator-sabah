// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
@testable import Nino

/// Zorunlu / isteğe bağlı güncelleme, TV en düşük sürümü ve TV paket aktarım ilerlemesi.
@MainActor
final class AppUpdateTests: XCTestCase {
    private func config(_ json: String) -> UpdateConfig? {
        UpdateConfig(json: try? JSONSerialization.jsonObject(with: Data(json.utf8)))
    }

    private func model() -> AppModel {
        let suite = "nino-appupdate-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let folders = AppFolders(support: FileManager.default.temporaryDirectory, logs: FileManager.default.temporaryDirectory)
        return AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
    }

    func testParsesServerShape() throws {
        let c = try XCTUnwrap(config(#"""
        {"ios":{"min":"4.5.0","latest":"4.6.0","url":"https://apps.apple.com/app/id6834953175",
                "notes":{"tr":"- Harita kartı TV'de kalır\n- Daha hızlı\n- Xbox 720p\n- dördüncü","en":["Map card stays","Faster"]},
                "size":50331648},
         "tv":{"min":"4.0.0","latest":"4.5.0"},"lg":{"min":"4.2.0"},"junk":1}
        """#))
        XCTAssertEqual(c.ios?.min, "4.5.0")
        XCTAssertEqual(c.ios?.notes["tr"], ["Harita kartı TV'de kalır", "Daha hızlı", "Xbox 720p"], "en çok üç madde, işaretsiz")
        XCTAssertEqual(c.ios?.notes["en"], ["Map card stays", "Faster"])
        XCTAssertEqual(c.ios?.sizeMB ?? 0, 48, accuracy: 0.01, "bayt → MB")
        XCTAssertEqual(c.tvEntry(brand: "lg")?.min, "4.2.0", "marka kaydı önce")
        XCTAssertEqual(c.tvEntry(brand: "samsung")?.min, "4.0.0")
        XCTAssertNil(config(#"{"ios":{"url":"https://x"}}"#), "sürümsüz kayıt yok sayılır")
        XCTAssertNil(config(#"{"ios":{"min":"4.5.0","url":"javascript:alert(1)"}}"#)?.ios?.url, "yalnız https/itms adresleri")
        XCTAssertEqual(config(#"{"ios":{"min":"1","sizeMB":12.5}}"#)?.ios?.sizeMB, 12.5)
    }

    func testDecision() throws {
        let c = try XCTUnwrap(config(#"{"ios":{"min":"4.5.0","latest":"4.6.0","notes":{"en":"Faster"}}}"#))
        guard case let .required(n) = AppUpdate.evaluate(c, version: "4.1.0", language: "tr") else { return XCTFail("zorunlu") }
        XCTAssertEqual(n.latest, "4.6.0")
        XCTAssertEqual(n.notes, ["Faster"], "dil yoksa İngilizce notlar")
        XCTAssertEqual(n.url, AppUpdate.storeURL, "adres yoksa App Store sayfası")
        guard case .optional = AppUpdate.evaluate(c, version: "4.5.0", language: "tr") else { return XCTFail("isteğe bağlı") }
        XCTAssertEqual(AppUpdate.evaluate(c, version: "4.6.0", language: "tr"), .none)
        XCTAssertEqual(AppUpdate.evaluate(c, version: "5.0", language: "tr"), .none)
        XCTAssertEqual(AppUpdate.evaluate(nil, version: "1.0", language: "tr"), .none, "bilgi yoksa serbest")
    }

    func testSizeText() {
        XCTAssertEqual(AppUpdate.sizeText(48.2), "48 MB")
        XCTAssertEqual(AppUpdate.sizeText(7.25), "7.2 MB")
        XCTAssertNil(AppUpdate.sizeText(nil))
    }

    func testLastKnownConfigIsUsedOffline() throws {
        let m = model()
        XCTAssertEqual(m.updateState, .none, "hiç bilgi yoksa serbest")
        let data = try JSONSerialization.data(withJSONObject: ["ios": ["min": "99.0.0"]])
        m.defaults.set(data, forKey: AppUpdate.cacheKey)
        m.updateConfig = AppUpdate.cached(m.defaults)
        guard case .required = m.updateState else { return XCTFail("son bilinen değer kullanılır") }
    }

    /// Güncelleme uygulamayı hiçbir zaman kilitlemez: desteklenmeyen sürümde de çeviri başlar, yalnız kart vurgulu.
    func testUnsupportedVersionNeverBlocks() async {
        let m = model()
        m.store.save(Data(repeating: 1, count: 8), for: Keys.accountID)
        m.store.save(PairedConsole(host: "192.0.2.1", name: "Deneme", registKey: Data("1a2b3c4d".utf8) + Data(count: 8),
                                   morning: Data(repeating: 7, count: 16)), for: Keys.console)
        let r = AppModel(store: m.store, defaults: m.defaults, folders: m.folders, ephemeral: true)
        r.useOutput(.computer)
        r.updateTestMode = "required"
        XCTAssertTrue(r.showsUpdateCard)
        await r.start()
        XCTAssertTrue(r.isRunning, "desteklenmeyen sürümde de çeviri başlar")
        r.stop()
        r.dismissUpdateCard()
        XCTAssertFalse(r.showsUpdateCard, "bu açılışta kapalı kalır")
        let next = AppModel(store: m.store, defaults: m.defaults, folders: m.folders, ephemeral: true)
        XCTAssertTrue(next.showsUpdateCard, "ertesi açılışta yeniden çıkar")
        next.updateTestMode = nil
    }

    func testOldTVAppIsFlaggedButNotBlocked() async {
        let m = model()
        _ = await m.pairTV(PairedTV(name: "Salon", host: "", brand: .androidTV))
        m.tvPackageVersions = [.androidTV: "4.5.0"]
        m.updateConfig = config(#"{"tv":{"min":"4.0.0"}}"#)
        m.tvAppReported(version: "0.1.0-beta.37", host: "")
        XCTAssertTrue(m.tvBelowMinimum, "vurgulu TV kartı")
        XCTAssertNotNil(m.tvUpdateOffer)
        m.tvAppReported(version: "4.5.0", host: "")
        XCTAssertFalse(m.tvBelowMinimum)
        XCTAssertNil(m.tvUpdateOffer)
    }

    func testTransferProgressText() {
        let t = TVTransfer()
        XCTAssertNil(t.current)
        t.report(.upload, done: 12_582_912, total: 25_165_824)
        let s = try! XCTUnwrap(t.current)
        XCTAssertEqual(s.fraction, 0.5, accuracy: 0.001)
        XCTAssertTrue(TransferProgressLine.text(s).hasSuffix("50% · 12.0 / 24.0 MB"), TransferProgressLine.text(s))
        t.clear()
        XCTAssertNil(t.current)
    }
}
