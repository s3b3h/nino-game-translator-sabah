// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import XCTest
@testable import NinoMacKit

/// Mac ekranındaki altyazı penceresi: kullanıcının koyduğu yer, satırlar gelip gittikçe kendiliğinden kaymaz.
@MainActor
final class SubtitleOverlayDriftTests: XCTestCase {
    private let key = "NSWindow Frame \(SubtitleOverlayController.savedFrameName)"

    override func setUp() { UserDefaults.standard.removeObject(forKey: key) }
    override func tearDown() { UserDefaults.standard.removeObject(forKey: key) }

    private func spin(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private func makeState() -> AppState {
        var s = MacSettings()
        s.output = .computer
        s.videoSource = .ps5
        s.gameConsole = .ps5
        return AppState(settings: s)
    }

    /// Kullanıcıya benzer yerlerden (üstten taşmış, menü çubuğu bölgesi, Dock bölgesi) kayıtla açılış.
    func testSavedPlacesSurviveLaunchAndLines() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("ekran yok") }
        let f = screen.frame
        let height = SubtitleOverlayController.height(fontSize: MacSettings().style.fontSize, scale: f.height / 1080)
        let strip = SubtitleOverlayController.textStripHeight(fontSize: MacSettings().style.fontSize, scale: f.height / 1080)
        let places = [NSRect(x: f.minX + 50, y: f.maxY - strip - 4, width: 900, height: height), // üstten taşmış
                      NSRect(x: f.minX + 300, y: f.maxY - height - 5, width: 700, height: height), // menü çubuğu
                      NSRect(x: f.minX + 200, y: f.minY + 2, width: 1000, height: height)]  // Dock
        for place in places {
            // Kayıttaki ekran bilgisi bilerek farklı (eski sürüm, başka çözünürlük).
            UserDefaults.standard.set("\(Int(place.minX)) \(Int(place.minY)) \(Int(place.width)) \(Int(place.height)) 0 0 1280 777 ",
                                      forKey: key)
            let state = makeState()
            let controller = SubtitleOverlayController(state: state)
            controller.start()
            var frames: [NSRect] = []
            for round in 0..<4 {
                state.lastLine = LiveLine(translated: "Satır \(round) " + String(repeating: "uzun ", count: round * 15),
                                          source: "x", origin: .engine)
                spin(0.2)
                frames.append(controller.panel?.frame ?? .zero)
                state.lastLine = nil
                spin(1.8)
                frames.append(controller.panel?.frame ?? .zero)
            }
            state.overlayAdjusting = true
            spin(0.3)
            frames.append(controller.panel?.frame ?? .zero)
            state.overlayAdjusting = false
            spin(0.3)
            frames.append(controller.panel?.frame ?? .zero)
            let wanted = NSRect(x: place.minX, y: place.minY, width: place.width, height: height)
            for fr in frames { XCTAssertEqual(fr, wanted, "\(NSStringFromRect(place)) → \(frames.map { NSStringFromRect($0) })") }
            controller.panel?.close()
        }
    }

    /// Pencere kendiliğinden (ekran değişimi, AppKit) başka yere giderse kullanıcının yerine geri konur.
    func testSystemMoveIsUndone() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("ekran yok") }
        let f = screen.frame
        UserDefaults.standard.set("\(Int(f.minX + 120)) \(Int(f.minY + 300)) 800 400 0 0 1920 1055 ", forKey: key)
        let state = makeState()
        let controller = SubtitleOverlayController(state: state)
        var logged: [String] = []
        controller.log = { logged.append($0) }
        controller.start()
        state.lastLine = LiveLine(translated: "Satır", source: "Line", origin: .engine)
        spin(0.3)
        let panel = try XCTUnwrap(controller.panel)
        let wanted = panel.frame
        XCTAssertEqual(wanted.minX, f.minX + 120)
        XCTAssertEqual(wanted.minY, f.minY + 300)
        panel.setFrame(wanted.offsetBy(dx: 0, dy: -250), display: false) // ör. ekran uyanınca AppKit taşıdı
        spin(0.2)
        XCTAssertEqual(panel.frame, wanted)
        panel.setFrame(wanted.offsetBy(dx: 40, dy: -40), display: false)
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        spin(0.2)
        XCTAssertEqual(panel.frame, wanted)
        XCTAssertFalse(logged.isEmpty, "kendiliğinden kayma günlüğe yazılır")
        // Kayıt değişmedi.
        XCTAssertEqual(SubtitleOverlayController.savedFrame(UserDefaults.standard.string(forKey: key))?.origin,
                       NSPoint(x: f.minX + 120, y: f.minY + 300))
        panel.close()
    }

    /// Kullanıcı taşıyıp bırakınca yeni yer kaydedilir ve sonraki açılışta aynen gelir.
    func testUserMoveIsSavedAndRestored() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("ekran yok") }
        let f = screen.frame
        let state = makeState()
        let controller = SubtitleOverlayController(state: state)
        controller.start()
        state.overlayAdjusting = true
        spin(0.3)
        let panel = try XCTUnwrap(controller.panel)
        controller.beginDrag()
        let moved = NSRect(x: f.minX + 77, y: f.maxY - 120, width: panel.frame.width, height: panel.frame.height)
        panel.setFrame(moved, display: false)
        spin(0.1)
        controller.endDrag()
        XCTAssertEqual(controller.userFrame, moved)
        state.overlayAdjusting = false
        spin(0.3)
        panel.close()

        let again = SubtitleOverlayController(state: state)
        again.start()
        state.lastLine = LiveLine(translated: "Yeni açılış", source: "x", origin: .engine)
        spin(0.3)
        XCTAssertEqual(again.panel?.frame, moved)
        again.panel?.close()
    }

    /// Kurulumdaki "Altyazıyı göster" denemesi Mac ekranındaki pencerede görünür.
    func testSetupTestLineShowsOnComputer() throws {
        guard NSScreen.screens.first != nil else { throw XCTSkip("ekran yok") }
        let state = makeState()
        XCTAssertFalse(SubtitleOverlayController.shouldShow(state))
        state.overlayTestLine = "Altyazılar burada görünecek."
        XCTAssertTrue(SubtitleOverlayController.shouldShow(state))
        let controller = SubtitleOverlayController(state: state)
        controller.start()
        spin(0.3)
        XCTAssertEqual(controller.panel?.isVisible, true)
        state.overlayTestLine = nil
        spin(0.3)
        XCTAssertEqual(controller.panel?.isVisible, false)
        controller.panel?.close()
    }

    /// Oyun penceresinden okunurken pencere bir an kaybolursa (akış yeniden kuruluyor) altyazı başka yere zıplamaz.
    func testWindowSourceKeepsLastGameAreaWhileWindowIsLost() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("ekran yok") }
        var s = MacSettings()
        s.output = .computer
        s.videoSource = .window
        s.gameConsole = .ps5
        let state = AppState(settings: s)
        let controller = SubtitleOverlayController(state: state)
        controller.start()
        state.gameAreaFrame = CGRect(x: screen.frame.minX + 100, y: screen.frame.minY + 100, width: 1280, height: 720)
        state.lastLine = LiveLine(translated: "Satır", source: "Line", origin: .engine)
        spin(0.3)
        let panel = try XCTUnwrap(controller.panel)
        let onGame = panel.frame
        state.gameAreaFrame = nil
        state.lastLine = LiveLine(translated: "İkinci satır", source: "Line 2", origin: .engine)
        spin(0.3)
        XCTAssertEqual(panel.frame, onGame)
        panel.close()
    }

    func testAnchoredFrameFallsBackWhileMonitorIsGoneButKeepsUserPlace() {
        let main = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let external = NSRect(x: 1920, y: 0, width: 2560, height: 1440)
        let user = NSRect(x: 2400, y: 200, width: 1000, height: 300)
        let fallback = NSRect(x: 100, y: 40, width: 800, height: 466)
        XCTAssertEqual(SubtitleOverlayController.anchoredFrame(user: user, height: 466, strip: 100,
                                                               screens: [main, external], fallback: fallback),
                       NSRect(x: 2400, y: 200, width: 1000, height: 466))
        XCTAssertEqual(SubtitleOverlayController.anchoredFrame(user: user, height: 466, strip: 100,
                                                               screens: [main], fallback: fallback), fallback)
        XCTAssertEqual(SubtitleOverlayController.anchoredFrame(user: nil, height: 466, strip: 100,
                                                               screens: [main], fallback: fallback), fallback)
    }

    func testFrameStaysPutWhileLinesComeAndGo() throws {
        guard NSScreen.screens.first != nil else { throw XCTSkip("ekran yok") }
        let state = makeState()
        let controller = SubtitleOverlayController(state: state)
        controller.start()
        state.lastLine = LiveLine(translated: "İlk satır", source: "First line", origin: .engine)
        spin(0.3)
        let panel = try XCTUnwrap(controller.panel)
        let start = panel.frame
        let texts = ["Kısa", "Bu biraz daha uzun bir altyazı satırı, iki satıra inebilir mi bakalım ne olacak",
                     "Paragraf\n\nikinci kısım", "Tamam", String(repeating: "uzun ", count: 60)]
        var frames: [NSRect] = []
        for round in 0..<6 {
            for text in texts {
                state.lastLine = LiveLine(translated: text + " \(round)", source: text, origin: .engine)
                spin(0.15)
                frames.append(panel.frame)
            }
            state.lastLine = nil
            spin(1.8)
            frames.append(panel.frame)
        }
        for f in frames { XCTAssertEqual(f, start, "kaydı: \(frames.map { NSStringFromRect($0) })") }
        panel.close()
    }
}
