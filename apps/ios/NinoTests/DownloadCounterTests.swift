// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
@testable import Nino

/// Ana ekrandaki toplam indirme sayacı: `/v1/config`'teki `downloads` alınır, saklanır, sonraki açılışta da görünür.
/// 4.5.3 (44) ve öncesinde yanıttan yalnız `update` alınıyor, sayaç gerçek kullanıcıda hiç güncellenmiyordu.
@MainActor
final class DownloadCounterTests: XCTestCase {
    private func parse(_ json: String) -> AppUpdate.ConfigResponse? { AppUpdate.parse(Data(json.utf8)) }

    func testDownloadsComeFromConfig() throws {
        let r = try XCTUnwrap(parse(#"{"ok":true,"update":{"ios":{"min":"4.0.0","latest":"4.5.3"}},"downloads":8124}"#))
        XCTAssertEqual(r.downloads, 8124)
        XCTAssertNotNil(r.update)
        // Güncelleme bilgisi yoksa da sayı alınır.
        XCTAssertEqual(parse(#"{"ok":true,"downloads":42}"#)?.downloads, 42)
    }

    func testBadDownloadsIgnored() {
        for bad in [#""8124""#, "0", "-3", "true", "12.5", "null"] {
            XCTAssertNil(parse(#"{"downloads":\#(bad)}"#)?.downloads, bad)
        }
        XCTAssertNil(parse("not json"))
    }

    func testModelStoresAndRestoresCount() {
        let suite = "nino-downloads-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let folders = AppFolders(support: FileManager.default.temporaryDirectory, logs: FileManager.default.temporaryDirectory)
        let m = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        XCTAssertEqual(m.downloadTotal, 0)
        m.applyConfig(AppUpdate.ConfigResponse(update: nil, downloads: 8124))
        XCTAssertEqual(m.downloadTotal, 8124)
        XCTAssertEqual(defaults.integer(forKey: Keys.downloadTotal), 8124)
        // Bozuk yanıt eski sayıyı silmez.
        m.applyConfig(AppUpdate.ConfigResponse(update: nil, downloads: nil))
        XCTAssertEqual(m.downloadTotal, 8124)
        let reopened = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        XCTAssertEqual(reopened.downloadTotal, 8124)
    }
}
