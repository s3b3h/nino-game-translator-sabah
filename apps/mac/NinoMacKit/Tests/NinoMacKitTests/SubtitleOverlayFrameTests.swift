// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import XCTest
@testable import NinoMacKit

/// Mac ekranındaki altyazı katmanı: panel ekranın üstünden ve yanlardan taşabilir, yalnız alttaki yazı şeridi
/// ekranda kalır. Kayıtlı yer açılışta aynı kuralla geri gelir.
@MainActor
final class SubtitleOverlayFrameTests: XCTestCase {
    private let screen = NSRect(x: 0, y: 0, width: 1920, height: 1080)
    private let strip: CGFloat = 100

    private func allowed(_ frame: NSRect, screens: [NSRect]? = nil) -> NSRect {
        SubtitleOverlayController.allowedFrame(frame, strip: strip, screens: screens ?? [screen])
    }

    func testPanelMayOverflowTopUntilTextReachesTop() {
        // 500 yüksekliğinde panel; yazı (alt 100) ekranın en üstüne dayanır, panelin 400'ü ekranın üstünde kalır.
        let wanted = NSRect(x: 400, y: 980, width: 1000, height: 500)
        XCTAssertEqual(allowed(wanted), wanted)
        XCTAssertGreaterThan(allowed(wanted).maxY, screen.maxY)
    }

    func testTextStripNeverLeavesTheTop() {
        let wanted = NSRect(x: 400, y: 1300, width: 1000, height: 500)
        XCTAssertEqual(allowed(wanted).minY, screen.maxY - strip)
        XCTAssertEqual(allowed(wanted).minX, 400)
        XCTAssertEqual(allowed(wanted).size, wanted.size)
    }

    func testTextStripNeverLeavesTheBottom() {
        XCTAssertEqual(allowed(NSRect(x: 400, y: -200, width: 1000, height: 500)).minY, 0)
    }

    func testSidesMayOverflowButKeepSomeWidth() {
        let keep = SubtitleOverlayController.minVisibleWidth
        let left = allowed(NSRect(x: -700, y: 50, width: 1000, height: 500))
        XCTAssertEqual(left.minX, -700) // 300 görünür
        XCTAssertEqual(allowed(NSRect(x: -5000, y: 50, width: 1000, height: 500)).maxX, keep)
        XCTAssertEqual(allowed(NSRect(x: 5000, y: 50, width: 1000, height: 500)).minX, screen.maxX - keep)
    }

    func testStripMayStraddleTwoStackedScreens() {
        let upper = NSRect(x: 0, y: 1080, width: 1920, height: 1080)
        let wanted = NSRect(x: 400, y: 1040, width: 1000, height: 500) // şerit iki ekranın arasında
        XCTAssertEqual(allowed(wanted, screens: [screen, upper]), wanted)
        // Üstteki ekranın da üstüne çıkamaz.
        XCTAssertEqual(allowed(NSRect(x: 400, y: 3000, width: 1000, height: 500), screens: [screen, upper]).minY,
                       upper.maxY - strip)
    }

    func testStripOffEveryScreenIsPulledToNearest() {
        let right = NSRect(x: 1920, y: 0, width: 1280, height: 800)
        let frame = allowed(NSRect(x: 2400, y: 900, width: 600, height: 400), screens: [screen, right])
        XCTAssertEqual(frame.minY, right.maxY - strip)
        XCTAssertEqual(frame.minX, 2400)
    }

    func testStripTallerThanPanelUsesPanelHeight() {
        let frame = SubtitleOverlayController.allowedFrame(NSRect(x: 0, y: 2000, width: 800, height: 60),
                                                           strip: 200, screens: [screen])
        XCTAssertEqual(frame.minY, screen.maxY - 60)
    }

    func testTextStripHeightFollowsFontSize() {
        XCTAssertEqual(SubtitleOverlayController.textStripHeight(fontSize: 40, scale: 1), 96)
        XCTAssertEqual(SubtitleOverlayController.textStripHeight(fontSize: 40, scale: 2), 192)
        XCTAssertLessThan(SubtitleOverlayController.textStripHeight(fontSize: 40, scale: 1),
                          SubtitleOverlayController.height(fontSize: 40, scale: 1))
    }

    /// Ayar kipinde de panel üstten taşabilir; üst çubuk ("Bitti") taşan kısım kadar aşağı iner.
    func testHiddenTopIsHowFarPanelOverflowsTheScreenTop() {
        XCTAssertEqual(SubtitleOverlayController.hiddenTop(panel: NSRect(x: 400, y: 980, width: 1000, height: 500),
                                                           screens: [screen]), 400)
        XCTAssertEqual(SubtitleOverlayController.hiddenTop(panel: NSRect(x: 400, y: 100, width: 1000, height: 500),
                                                           screens: [screen]), 0)
        // Üstte başka ekran varsa taşma o ekranda görünür: gizli değil.
        let upper = NSRect(x: 0, y: 1080, width: 1920, height: 1080)
        XCTAssertEqual(SubtitleOverlayController.hiddenTop(panel: NSRect(x: 400, y: 980, width: 1000, height: 500),
                                                           screens: [screen, upper]), 0)
    }

    // MARK: Kayıtlı yer

    func testSavedFrameParsesAppKitString() {
        XCTAssertEqual(SubtitleOverlayController.savedFrame("400 980 1000 500 0 0 1920 1055 "),
                       NSRect(x: 400, y: 980, width: 1000, height: 500))
        XCTAssertNil(SubtitleOverlayController.savedFrame(nil))
        XCTAssertNil(SubtitleOverlayController.savedFrame("bozuk"))
        XCTAssertNil(SubtitleOverlayController.savedFrame("1 2 0 0 0 0 1920 1080"))
    }

    func testSavedFrameAboveTopIsNotRejected() {
        let saved = NSRect(x: 400, y: 980, width: 1000, height: 500)
        XCTAssertTrue(SubtitleOverlayController.isOnConnectedScreen(saved, strip: strip, screens: [screen]))
        XCTAssertEqual(allowed(saved), saved)
        // Ekranı çıkarılmış bir monitördeki kayıt reddedilir (varsayılan yere döner).
        XCTAssertFalse(SubtitleOverlayController.isOnConnectedScreen(NSRect(x: 4000, y: 0, width: 800, height: 400),
                                                                     strip: strip, screens: [screen]))
    }

    // MARK: Gerçek panel

    func testRealPanelKeepsFrameAboveTheScreen() throws {
        guard let main = NSScreen.screens.first?.frame else { throw XCTSkip("ekran yok") }
        let panel = SubtitleOverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400),
                                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.keepVisibleHeight = 100
        let wanted = NSRect(x: main.minX + 100, y: main.maxY - 100, width: 800, height: 400)
        XCTAssertEqual(panel.constrainFrameRect(wanted, to: NSScreen.screens.first), wanted)
        panel.setFrame(wanted, display: false)
        XCTAssertEqual(panel.frame, wanted)
        panel.close()
    }
}
