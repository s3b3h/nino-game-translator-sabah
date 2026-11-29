// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI
import XCTest
@testable import NinoMacKit

/// Fiş balonu normalde soluk; fareyle, fiş kullanımıyla ve ilk açılışta görünür.
@MainActor
final class PlugHintTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    func testRules() {
        var v = PlugHintVisibility(learned: false)
        XCTAssertTrue(v.isVisible(at: t0), "fiş hiç kullanılmadı: hep görünür")
        XCTAssertNil(v.nextChange(after: t0))
        v.plugUsed(now: t0)
        XCTAssertTrue(v.learned)
        XCTAssertTrue(v.isVisible(at: t0.addingTimeInterval(1.9)), "kullanınca 2 sn görünür")
        XCTAssertFalse(v.isVisible(at: t0.addingTimeInterval(2)))
        XCTAssertEqual(v.nextChange(after: t0), t0.addingTimeInterval(2))

        let t1 = t0.addingTimeInterval(10)
        v.hoverChanged(true, now: t1)
        XCTAssertTrue(v.isVisible(at: t1.addingTimeInterval(60)), "fare üstündeyken hep görünür")
        XCTAssertNil(v.nextChange(after: t1))
        v.hoverChanged(false, now: t1.addingTimeInterval(60))
        XCTAssertTrue(v.isVisible(at: t1.addingTimeInterval(60.9)), "çıkınca 1 sn daha")
        XCTAssertFalse(v.isVisible(at: t1.addingTimeInterval(61)))

        // Uzun süre (Enter'ın 2 sn'si) kısa süreyle (farenin 1 sn'si) kısalmaz.
        let t2 = t0.addingTimeInterval(100)
        v.plugUsed(now: t2)
        v.hoverChanged(true, now: t2)
        v.hoverChanged(false, now: t2.addingTimeInterval(0.1))
        XCTAssertTrue(v.isVisible(at: t2.addingTimeInterval(1.5)))
        XCTAssertFalse(v.isVisible(at: t2.addingTimeInterval(2)))
        XCTAssertLessThanOrEqual(PlugHintVisibility.fadedOpacity, 0.1)
    }

    func testUIStateWithFakeClockAndPersistentFlag() throws {
        let suite = "nino-plughint-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = t0
        let ui = HomeUIState(skipIntro: true, hintDefaults: defaults, clock: { now })
        XCTAssertTrue(ui.plugHintVisible, "ilk açılış: görünür")

        // Enter fişi kullanır: bayrak kalıcı, balon 2 sn görünür sonra solar.
        let state = PreviewEngine.sampleState()
        state.translation = .on
        XCTAssertTrue(ui.handleReturnKey(state))
        XCTAssertTrue(defaults.bool(forKey: PlugHintVisibility.learnedKey))
        XCTAssertTrue(ui.plugHintVisible)
        now = t0.addingTimeInterval(2.1)
        ui.refreshPlugHint() // zamanlayıcının yaptığı
        XCTAssertFalse(ui.plugHintVisible)

        ui.plugHintHover(true)
        XCTAssertTrue(ui.plugHintVisible)
        ui.plugHintHover(false)
        now = now.addingTimeInterval(0.5)
        ui.refreshPlugHint()
        XCTAssertTrue(ui.plugHintVisible)
        now = now.addingTimeInterval(0.6)
        ui.refreshPlugHint()
        XCTAssertFalse(ui.plugHintVisible)

        // Sonraki açılış: bayrak okunur, soluk başlar.
        XCTAssertFalse(HomeUIState(hintDefaults: defaults).plugHintVisible)
        // Bayrak yeri yoksa (ekran görüntüleri) soluk başlar.
        XCTAssertFalse(HomeUIState(skipIntro: true).plugHintVisible)
    }

    func testRealTimerFades() async throws {
        let suite = "nino-plughint-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: PlugHintVisibility.learnedKey)
        let ui = HomeUIState(skipIntro: true, hintDefaults: defaults)
        ui.plugHintHover(true)
        ui.plugHintHover(false)
        XCTAssertTrue(ui.plugHintVisible)
        try await Task.sleep(for: .milliseconds(1300))
        XCTAssertFalse(ui.plugHintVisible, "zamanlayıcı 1 sn sonra soldurur")
    }

    /// Görüntü (tr): normal (soluk), fare üstünde (görünür), ilk açılış (görünür); takılı ve çıkık.
    func testPlugHintVisibilitySnapshots() throws {
        NinoFonts.registerBundledFonts()
        let renderer = HomeSnapshotTests()
        for on in [true, false] {
            for mode in ["faded", "hover", "first"] {
                let state = PreviewEngine.sampleState()
                state.settings.homeStyle = .livingRoom
                if on {
                    state.translation = .on
                    state.source = .ps5(.streaming)
                    state.connectedDisplays = 1
                }
                let suite = "nino-plughint-\(UUID().uuidString)"
                let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
                defer { defaults.removePersistentDomain(forName: suite) }
                defaults.set(mode != "first", forKey: PlugHintVisibility.learnedKey)
                let ui = HomeUIState(skipIntro: true, hintDefaults: defaults)
                if mode == "hover" { ui.plugHintHover(true) }
                try renderer.render(MainWindowView(state: state, ui: ui), size: CGSize(width: 1040, height: 720),
                                    scheme: .dark, name: "home-plug-hint-\(mode)-tr-\(on ? "on" : "off")")
            }
        }
    }
}

/// Fişi kullanıcı çıkarınca admin modunun açılışta başlamaması için bayrak yazılır; takınca kalkar.
@MainActor
final class UserUnpluggedFlagTests: XCTestCase {
    func testTogglePlugRecordsUserUnplugged() {
        let d = UserDefaults(suiteName: "nino-unplug-\(UUID().uuidString)")!
        let state = PreviewEngine.sampleState()
        let engine = PreviewEngine(state: state)
        defer { withExtendedLifetime(engine) {} }
        let ui = HomeUIState(skipIntro: true, hintDefaults: d)
        state.connectedDisplays = 1
        XCTAssertTrue(state.canStart)
        ui.togglePlug(state)   // takar
        XCTAssertEqual(state.translation, .on)
        XCTAssertFalse(d.bool(forKey: AdminModeRules.userUnpluggedKey))
        ui.togglePlug(state)   // çıkarır
        XCTAssertTrue(d.bool(forKey: AdminModeRules.userUnpluggedKey))
        ui.togglePlug(state)   // yeniden takar
        XCTAssertFalse(d.bool(forKey: AdminModeRules.userUnpluggedKey))
    }
}
