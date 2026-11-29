// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI
import XCTest
@testable import NinoMacKit

/// Mac ekranındaki altyazı katmanı ve fare: ayar kipi kapalıyken yalnız görünen yazı tutulup taşınır, öbür her yer
/// tıklamayı alttaki pencereye geçirir; oyun alanına bağlıyken taşınmaz.
@MainActor
final class SubtitleOverlayMouseTests: XCTestCase {
    func testMouseModes() {
        typealias C = SubtitleOverlayController
        XCTAssertEqual(C.mouseMode(adjusting: true, clickThrough: true, followsGameArea: false), .all)
        XCTAssertEqual(C.mouseMode(adjusting: true, clickThrough: false, followsGameArea: false), .all)
        XCTAssertEqual(C.mouseMode(adjusting: false, clickThrough: false, followsGameArea: false), .textOnly)
        XCTAssertEqual(C.mouseMode(adjusting: false, clickThrough: true, followsGameArea: false), .none)
        XCTAssertEqual(C.mouseMode(adjusting: false, clickThrough: true, followsGameArea: true), .none)
        XCTAssertEqual(C.mouseMode(adjusting: false, clickThrough: false, followsGameArea: true), .all)
    }

    func testOverTextOnlyInsideVisibleLines() {
        let rects = [CGRect(x: 200, y: 400, width: 400, height: 50), CGRect(x: 250, y: 460, width: 300, height: 40)]
        XCTAssertTrue(SubtitleOverlayController.isOverText(CGPoint(x: 300, y: 420), rects: rects))
        XCTAssertTrue(SubtitleOverlayController.isOverText(CGPoint(x: 400, y: 480), rects: rects))
        XCTAssertTrue(SubtitleOverlayController.isOverText(CGPoint(x: 197, y: 420), rects: rects)) // kenar payı
        XCTAssertFalse(SubtitleOverlayController.isOverText(CGPoint(x: 100, y: 420), rects: rects))
        XCTAssertFalse(SubtitleOverlayController.isOverText(CGPoint(x: 400, y: 100), rects: rects)) // panelin boş üstü
        XCTAssertFalse(SubtitleOverlayController.isOverText(CGPoint(x: 0, y: 0), rects: [.zero]))
        XCTAssertFalse(SubtitleOverlayController.isOverText(CGPoint(x: 300, y: 420), rects: []))
    }

    func testHostingViewHitTestsOnlyText() {
        let panel = SubtitleOverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400),
                                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        let host = ClickThroughHostingView(rootView: Color.red.frame(width: 800, height: 400))
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        // Yazı alt şeritte: sol üst başlangıçla y 300…380.
        host.catches = { SubtitleOverlayController.isOverText($0, rects: [CGRect(x: 100, y: 300, width: 600, height: 80)]) }
        let base = host.superview.map { host.convert(NSPoint(x: 0, y: 0), to: $0) } ?? .zero
        func hit(_ x: CGFloat, _ yFromBottom: CGFloat) -> NSView? {
            host.hitTest(NSPoint(x: base.x + x, y: base.y + (host.isFlipped ? 400 - yFromBottom : yFromBottom)))
        }
        let inside = hit(400, 60)      // yazının üstü
        XCTAssertNil(hit(400, 300))    // panelin boş üstü
        XCTAssertNil(hit(20, 60))      // yazının yanı
        host.catches = nil             // ayar kipi: her yer SwiftUI'ın kendi vuruş testine gider
        XCTAssertTrue(inside === hit(400, 60))
        host.catches = { _ in true }
        XCTAssertTrue(hit(400, 300) === { host.catches = nil; return hit(400, 300) }())
        panel.close()
    }

    func testTextFramesReachTheController() throws {
        let state = PreviewEngine.sampleState()
        state.overlayAdjusting = false
        let stack = SubtitleStack()
        stack.push("Buraya gel, hemen.", stackPrevious: false)
        let controller = SubtitleOverlayController(state: state)
        let host = NSHostingView(rootView: SubtitleOverlayContent(state: state, stack: stack, mover: controller))
        host.frame = NSRect(x: 0, y: 0, width: 1000, height: 500)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let rect = try XCTUnwrap(controller.textRects.first)
        XCTAssertGreaterThan(rect.width, 20)
        XCTAssertLessThan(rect.width, 1000)          // yazı kadar, satır boyu değil
        XCTAssertGreaterThan(rect.midY, 250)          // altta (sol üst başlangıç)
        XCTAssertFalse(SubtitleOverlayController.isOverText(CGPoint(x: 500, y: 40), rects: controller.textRects))
        window.close()
    }
}
