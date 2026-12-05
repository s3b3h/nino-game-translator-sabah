// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI
import XCTest
@testable import NinoMacKit

/// Sihirbazdan ve sayfalardan çıkış: × düğmesi, "Bitti", "Kurulumdan çıkılsın mı?", Esc ve ⌘W.
/// Ekran görüntüleri `apps/mac/snapshots/close-*.png`. Motor `PreviewEngine`; ağa ve Anahtarlığa dokunmaz.
@MainActor
final class SetupCloseTests: XCTestCase {
    override func setUp() async throws {
        NinoFonts.registerBundledFonts()
    }

    private var engines: [PreviewEngine] = []

    /// Kurulumu bitmiş, TV'si eşli durum (ana ekran).
    private func homeState(language: String = "tr") -> AppState {
        let state = PreviewEngine.sampleState()
        state.settings.targetLanguage = language
        state.connectedDisplays = 1
        engines.append(PreviewEngine(state: state))
        return state
    }

    /// Sıfırdan ilk kurulum.
    private func firstRunState(language: String = "tr") -> AppState {
        var settings = MacSettings()
        settings.targetLanguage = language
        let state = AppState(settings: settings)
        engines.append(PreviewEngine(state: state))
        return state
    }

    // MARK: Tek adım için açılan sihirbaz

    func testSingleStepFromHomeClosesStraightToHome() {
        let state = homeState()
        state.openSetup(at: .tv)
        XCTAssertFalse(state.showsHome)
        XCTAssertTrue(state.setupIsSingleStep)
        XCTAssertTrue(SetupFlow.showsDone(state))
        state.overlayAdjusting = true
        XCTAssertEqual(state.closeSetup(), .closedSetup)
        XCTAssertTrue(state.isSetupComplete)
        XCTAssertTrue(state.showsHome)
        XCTAssertFalse(state.setupOpenedFromHome)
        XCTAssertFalse(state.overlayAdjusting)
        XCTAssertFalse(state.setup.exitQuestionOpen)
    }

    func testDoneOnTestStepReturnsHomeWithoutRewritingRecord() {
        let state = homeState()
        let engine = engines.last!
        state.openSetup(at: .tv)
        SetupFlow.goNext(state)
        XCTAssertEqual(state.setupStep, .test)
        // Deneme adımında ileri düğmesi yok: tek çıkış "Bitti" (ve ×).
        XCTAssertEqual(SetupFlow.forwardButton(state), .none)
        XCTAssertTrue(SetupFlow.showsDone(state))
        state.returnHomeFromSetup()
        XCTAssertTrue(state.isSetupComplete)
        XCTAssertFalse(engine.calls.contains("setupFinished"))
    }

    func testDoneHiddenOnLastStepAndInFirstRun() {
        let state = homeState()
        state.openSetup(at: .betterTranslation)
        XCTAssertFalse(SetupFlow.showsDone(state))
        let first = firstRunState()
        first.setupStep = .tv
        XCTAssertFalse(SetupFlow.showsDone(first))
    }

    func testSettingsTVButtonOpensSingleStep() {
        let state = homeState()
        state.open(.settings)
        state.activeSheet = nil
        state.openSetup(at: .tv)
        XCTAssertTrue(state.setupIsSingleStep)
    }

    // MARK: İlk kurulum

    func testFirstRunCloseAsksThenLeavesAndResumes() {
        let state = firstRunState()
        let engine = engines.last!
        SetupFlow.chooseConsole(.ps5, state)
        SetupFlow.goNext(state)
        SetupFlow.goNext(state)
        XCTAssertEqual(state.setupStep, .psnLogin)

        XCTAssertEqual(state.closeSetup(), .askedToLeave)
        XCTAssertTrue(state.setup.exitQuestionOpen)
        XCTAssertFalse(state.showsHome)
        state.stayInSetup()
        XCTAssertFalse(state.setup.exitQuestionOpen)
        XCTAssertEqual(state.setupStep, .psnLogin)

        state.closeSetup()
        state.leaveSetupForNow()
        XCTAssertTrue(state.showsHome)
        XCTAssertTrue(state.setupPaused)
        XCTAssertFalse(state.isSetupComplete, "kurulum bitmiş sayılmaz")
        XCTAssertFalse(engine.calls.contains("setupFinished"), "\"bitti\" kaydı yazılmaz")
        XCTAssertEqual(state.setupStep, .psnLogin, "kalınan adım saklanır")

        state.resumeSetup()
        XCTAssertFalse(state.showsHome)
        XCTAssertFalse(state.setupPaused)
        XCTAssertEqual(state.setupStep, .psnLogin)
        XCTAssertFalse(state.setupOpenedFromHome, "yine tam akış: × yine sorar")
        XCTAssertEqual(state.closeSetup(), .askedToLeave)
    }

    func testPausedHomePathsResumeAtSavedStep() {
        // Fiş (Enter dahil) ve alt şeritteki TV ögesi kaldığı adımı açar.
        let state = firstRunState()
        state.setupStep = .console
        state.closeSetup()
        state.leaveSetupForNow()
        let ui = HomeUIState(skipIntro: true)
        XCTAssertTrue(ui.handleReturnKey(state))
        XCTAssertEqual(state.setupStep, .console)
        XCTAssertFalse(state.setupPaused)
        XCTAssertEqual(state.translation, .off)

        state.closeSetup()
        state.leaveSetupForNow()
        state.openSetup(at: .tv)
        XCTAssertEqual(state.setupStep, .console)
        XCTAssertFalse(state.setupPaused)

        state.closeSetup()
        state.leaveSetupForNow()
        SetupFlow.playOnThisComputer(state)
        XCTAssertFalse(state.setupPaused)
        XCTAssertTrue(state.isSetupComplete)
    }

    // MARK: Esc ve ⌘W

    func testCloseKeyOrder() {
        let state = homeState()
        XCTAssertEqual(state.handleCloseKey(), .ignored, "ana ekranda ⌘W pencereye kalır")
        for sheet in [Sheet.settings, .settingsTranslation, .settingsAPIKeys, .history, .about, .health, .reportProblem, .askNino, .xbox] {
            state.open(sheet)
            XCTAssertEqual(state.handleCloseKey(), .closedSheet, sheet.rawValue)
            XCTAssertNil(state.activeSheet)
            XCTAssertTrue(state.showsHome)
        }
        state.openSetup(at: .tv)
        XCTAssertEqual(state.handleCloseKey(), .closedSetup)
        XCTAssertTrue(state.showsHome)

        let first = firstRunState()
        XCTAssertEqual(first.handleCloseKey(), .askedToLeave)
        XCTAssertEqual(first.handleCloseKey(), .stayed, "soru açıkken Esc kurulumda bırakır")
        XCTAssertFalse(first.setup.exitQuestionOpen)
        XCTAssertFalse(first.showsHome)
    }

    func testCloseKeyMatching() {
        XCTAssertTrue(CloseKeyShortcut.isCloseKey(keyCode: 53, characters: "\u{1b}", modifiers: []))
        XCTAssertFalse(CloseKeyShortcut.isCloseKey(keyCode: 53, characters: "\u{1b}", modifiers: [.command]))
        XCTAssertTrue(CloseKeyShortcut.isCloseKey(keyCode: 13, characters: "w", modifiers: [.command]))
        // Türkçe F klavyede W başka yerde: karakter "w" ise kabul.
        XCTAssertTrue(CloseKeyShortcut.isCloseKey(keyCode: 6, characters: "w", modifiers: [.command]))
        // Arapça düzen: karakter Latin değil, tuş W.
        XCTAssertTrue(CloseKeyShortcut.isCloseKey(keyCode: 13, characters: "ص", modifiers: [.command]))
        XCTAssertFalse(CloseKeyShortcut.isCloseKey(keyCode: 13, characters: "w", modifiers: [.command, .shift]))
        XCTAssertFalse(CloseKeyShortcut.isCloseKey(keyCode: 13, characters: "w", modifiers: []))
        XCTAssertFalse(CloseKeyShortcut.isCloseKey(keyCode: 13, characters: "z", modifiers: [.command]))
    }

    func testCloseKeyOnlyForMainWindowAndItsSheet() {
        let main = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled],
                            backing: .buffered, defer: true)
        let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled],
                             backing: .buffered, defer: true)
        func handles(_ eventWindow: NSWindow?, repeatKey: Bool = false) -> Bool {
            CloseKeyShortcut.shouldHandle(keyCode: 53, characters: "\u{1b}", modifiers: [], isRepeat: repeatKey,
                                          window: main, eventWindow: eventWindow)
        }
        XCTAssertTrue(handles(main))
        XCTAssertFalse(handles(other), "yayın penceresi ve ekran dışı pencere kendi tuşunu alır")
        XCTAssertFalse(handles(nil))
        XCTAssertFalse(handles(main, repeatKey: true))
    }

    /// Gerçek `NSEvent` tuş olayları, izleyicinin kullandığı yoldan (`CloseKeyShortcut.handle`).
    /// (Test sürecinde NSApp olay döngüsü yerel izleyiciye olay ulaştırmıyor; bu yüzden olay doğrudan verilir.)
    func testRealKeyEventsCloseSheetAndSetupButNotWindow() throws {
        let state = homeState()
        let window = NSWindow(contentRect: NSRect(x: -3000, y: -3000, width: 300, height: 200),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }

        func press(_ chars: String, keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                                       timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                                       characters: chars, charactersIgnoringModifiers: chars,
                                                       isARepeat: false, keyCode: keyCode))
            XCTAssertTrue(event.window === window)
            return CloseKeyShortcut.handle(event, in: window) { state.handleCloseKey() != .ignored }
        }

        state.openSetup(at: .tv)
        XCTAssertTrue(try press("\u{1b}", keyCode: 53, []))
        XCTAssertTrue(state.showsHome, "Esc tek adımlık sihirbazı kapattı")

        state.open(.history)
        XCTAssertTrue(try press("w", keyCode: 13, [.command]))
        XCTAssertNil(state.activeSheet, "⌘W sayfayı kapattı")

        XCTAssertFalse(try press("w", keyCode: 13, [.command]), "ana ekranda ⌘W olayı pencereye bırakılır")
        XCTAssertFalse(try press("\u{1b}", keyCode: 53, []))
        XCTAssertTrue(window.isVisible)
    }

    // MARK: Ekran görüntüleri

    private func shot(_ state: AppState, _ name: String, height: CGFloat = 900) throws {
        let language = MainWindowView.interfaceLanguage(for: state.settings.targetLanguage)
        try render(MainWindowView(state: state, ui: HomeUIState(skipIntro: true)),
                   size: CGSize(width: 1040, height: height), locale: language, name: name)
    }

    func testSnapshots() throws {
        for language in ["tr", "ar"] {
            // Ana ekrandan TV adımına: sağ üstte ×, altta Devam (ikincil) + Bitti.
            let tv = homeState(language: language)
            tv.openSetup(at: .tv)
            tv.tvInstall = .installed(version: "4.1.0")
            try shot(tv, "close-single-step-tv-\(language)", height: 960)
            // "Deneyelim": ileri düğmesi yok, yalnız Bitti.
            SetupFlow.goNext(tv)
            try shot(tv, "close-single-step-test-\(language)")

            // İlk kurulum: × sorusu.
            let first = firstRunState(language: language)
            SetupFlow.chooseConsole(.ps5, first)
            first.closeSetup()
            try shot(first, "close-first-run-question-\(language)")
            // Çıkınca ana ekran ve "Kuruluma devam et" şeridi.
            first.leaveSetupForNow()
            try shot(first, "close-first-run-paused-home-\(language)", height: 720)

            // Ayarlar alt sayfası: "‹ Ayarlar" ve sağ üstte "Bitti".
            let settings = homeState(language: language)
            let size = SettingsView.size
            try render(SettingsView(state: settings, ui: SettingsUIState(section: .connection), size: size),
                       size: size, locale: language, name: "close-settings-subpage-\(language)")
        }
    }

    private func render<V: View>(_ view: V, size: CGSize, locale: String, name: String) throws {
        let content = view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, NinoL10n.isRightToLeft(languageCode: locale) ? .rightToLeft : .leftToRight)
            .environment(\.ninoStaticRendering, true)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(size)
        let image: NSImage = try XCTUnwrap(renderer.nsImage, "\(name) çizilemedi")
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        let png = try XCTUnwrap(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
        let folder = HomeSnapshotTests.snapshotFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: folder.appendingPathComponent(name + ".png"))
    }
}
