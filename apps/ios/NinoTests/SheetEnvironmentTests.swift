// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI
import XCTest
@testable import Nino

/// 4.5.0 (42) TestFlight çökmesi: "Nino'ya Sor" sayfası ortamda modeli bulamadı (EnvironmentObject.error()).
/// Sayfalar artık modeli `withAppModel()` ile açıkça alıyor; sunan görünümün ortamı olmasa da çizilir.
@MainActor
final class SheetEnvironmentTests: XCTestCase {
    private struct NeedsModel: View {
        @EnvironmentObject var model: AppModel
        var body: some View { Text(model.settings.targetLanguage) }
    }

    func testSheetContentGetsModelWithoutParentEnvironment() {
        let suite = "nino-sheet-env-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let folders = AppFolders(support: FileManager.default.temporaryDirectory, logs: FileManager.default.temporaryDirectory)
        let model = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        let old = AppModel.current
        AppModel.current = model
        defer { AppModel.current = old }

        let host = UIHostingController(rootView: NeedsModel().withAppModel())
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 200)
        host.view.layoutIfNeeded()  // ortamda model yoksa burada çökerdi
        XCTAssertNotNil(host.view)
    }

    func testAskNinoSheetDrawsWithOnlyWithAppModel() {
        let suite = "nino-sheet-ask-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let folders = AppFolders(support: FileManager.default.temporaryDirectory, logs: FileManager.default.temporaryDirectory)
        let model = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        let old = AppModel.current
        AppModel.current = model
        defer { AppModel.current = old }

        for view in [AnyView(AskNinoSheet().withAppModel()), AnyView(ReportProblemSheet().withAppModel())] {
            let host = UIHostingController(rootView: view)
            host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
            host.view.layoutIfNeeded()
        }
    }
}

final class HomeVersionTests: XCTestCase {
    func testHomeShowsFullVersion() {
        XCTAssertEqual(HomeStyle.shortVersion("4.5.4"), "V4.5.4")
        XCTAssertEqual(HomeStyle.shortVersion("4.5"), "V4.5")
        XCTAssertEqual(HomeStyle.shortVersion(""), "")
    }
}
