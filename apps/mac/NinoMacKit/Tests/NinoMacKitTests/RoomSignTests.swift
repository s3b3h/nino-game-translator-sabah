// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI
import XCTest
@testable import NinoMacKit

/// Oyun odası tabelası: yazı kuralları, soru kuralı (bölge/dil, bir kez), sahne yerleşimi ve ekran görüntüleri.
@MainActor
final class RoomSignTests: XCTestCase {
    override func setUp() async throws {
        NinoFonts.registerBundledFonts()
    }

    // MARK: Yazı

    func testSignText() {
        XCTAssertEqual(RoomSign.text(name: "Yunus", uppercaseLanguage: "tr"),
                       RoomSign.Content(string: "YUNUS'S GAMING ROOM", arabic: false))
        // Kesme işareti adın sonuna bakmaz.
        XCTAssertEqual(RoomSign.text(name: "Kris", uppercaseLanguage: "en")?.string, "KRIS'S GAMING ROOM")
        // Türkçede i → İ; başka dilde I.
        XCTAssertEqual(RoomSign.text(name: "ali", uppercaseLanguage: "tr")?.string, "ALİ'S GAMING ROOM")
        XCTAssertEqual(RoomSign.text(name: "ali", uppercaseLanguage: "en")?.string, "ALI'S GAMING ROOM")
        // Arapça harfli ad: Arapça kalıp (arayüz dili ne olursa olsun).
        XCTAssertEqual(RoomSign.text(name: "أحمد", uppercaseLanguage: "tr"),
                       RoomSign.Content(string: "غرفة ألعاب أحمد", arabic: true))
        XCTAssertEqual(RoomSign.text(name: "Ahmed", uppercaseLanguage: "ar")?.arabic, false)
        XCTAssertNil(RoomSign.text(name: "   ", uppercaseLanguage: "tr"))

        var settings = MacSettings()
        settings.roomName = "Yunus"
        XCTAssertNil(RoomSign.text(for: settings, uppercaseLanguage: "tr"), "anahtar kapalıyken tabela yok")
        settings.roomSign = true
        XCTAssertNotNil(RoomSign.text(for: settings, uppercaseLanguage: "tr"))
    }

    func testNameLimitsAndDefault() {
        XCTAssertEqual(RoomSign.limit("ABCDEFGHIJKLMNOPQRS").count, 16)
        XCTAssertEqual(RoomSign.limit("Ali "), "Ali ", "yazarken boşluk silinmez")
        XCTAssertEqual(RoomSign.clean("  Ali  "), "Ali")
        XCTAssertEqual(RoomSign.defaultName(fullUserName: "Yunus Demirbag"), "Yunus")
        XCTAssertEqual(RoomSign.defaultName(fullUserName: "", shortUserName: "yunus"), "yunus")
        XCTAssertEqual(RoomSign.defaultName(fullUserName: "Abcdefghijklmnopqrstu X").count, 16)
    }

    func testSettingsRoundTripAndOldRecords() throws {
        var settings = MacSettings()
        settings.roomSign = true
        settings.roomName = "Yunus"
        XCTAssertEqual(MacSettings.decode(settings.encoded()), settings)
        // Eski kayıtta alan yok: kapalı, ad boş; diğer alanlar kaybolmaz.
        let old = try XCTUnwrap(MacSettings.decode(Data(#"{"targetLanguage":"ar","future":1}"#.utf8)))
        XCTAssertFalse(old.roomSign)
        XCTAssertEqual(old.roomName, "")
        XCTAssertNotNil(old.unknownFields["future"])
        XCTAssertEqual(MacSettings.decode(Data(#"{"roomName":"ABCDEFGHIJKLMNOPQRS"}"#.utf8))?.roomName.count, 16)
    }

    // MARK: Ne zaman sorulur

    func testAskRule() {
        func ask(asked: Bool = false, on: Bool = false, region: String?, system: [String] = ["en-US"],
                 interface: String = "en") -> Bool {
            RoomSign.shouldAsk(asked: asked, signOn: on, regionCode: region, systemLanguages: system,
                               interfaceLanguage: interface)
        }
        XCTAssertTrue(ask(region: "TR"))
        XCTAssertTrue(ask(region: "SA"))
        XCTAssertTrue(ask(region: "EG"))
        XCTAssertTrue(ask(region: "AE"))
        XCTAssertFalse(ask(region: "US"))
        XCTAssertFalse(ask(region: "DE", system: ["tr-DE"], interface: "tr"), "yalnız bölge TR")
        XCTAssertFalse(ask(region: "ID", interface: "id"))
        XCTAssertTrue(ask(region: "US", interface: "ar"), "arayüz Arapça")
        XCTAssertTrue(ask(region: "GB", system: ["ar-GB", "en-GB"]), "sistem dili Arapça")
        XCTAssertTrue(ask(region: nil, interface: "ar"))
        XCTAssertFalse(ask(asked: true, region: "TR"), "bir kez")
        XCTAssertFalse(ask(on: true, region: "TR"), "tabela zaten açık")
    }

    private func suite() -> UserDefaults {
        let name = "nino.roomsign.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    private let turkey = RoomQuestionContext(regionCode: "TR", systemLanguages: ["tr-TR"], fullUserName: "Yunus Demirbag")

    func testAskedOnceAcrossLaunches() {
        let defaults = suite()
        let state = PreviewEngine.sampleState()
        let first = HomeUIState(skipIntro: true, hintDefaults: defaults)
        first.considerRoomQuestion(state, context: turkey)
        XCTAssertTrue(first.roomQuestionOpen)
        XCTAssertEqual(first.roomQuestionDraft, "Yunus", "öneri: hesap adının ilk sözcüğü")
        XCTAssertFalse(first.handleReturnKey(state), "soru açıkken Enter fişe gitmez")
        first.skipRoomQuestion()
        XCTAssertFalse(first.roomQuestionOpen)
        XCTAssertFalse(state.settings.roomSign, "atlanınca tabela yok")
        first.considerRoomQuestion(state, context: turkey)
        XCTAssertFalse(first.roomQuestionOpen)

        // Sonraki açılış (güncelleme sonrası dahil): bayrak kalıcı, yeniden sorulmaz.
        let second = HomeUIState(skipIntro: true, hintDefaults: defaults)
        second.considerRoomQuestion(state, context: turkey)
        XCTAssertFalse(second.roomQuestionOpen)
    }

    func testSaveTurnsSignOn() {
        let defaults = suite()
        let state = PreviewEngine.sampleState()
        let ui = HomeUIState(skipIntro: true, hintDefaults: defaults)
        ui.considerRoomQuestion(state, context: turkey)
        ui.roomQuestionDraft = "  "
        ui.saveRoomQuestion(state)
        XCTAssertTrue(ui.roomQuestionOpen, "boş adla kaydedilmez")
        ui.roomQuestionDraft = " Mehmet "
        ui.saveRoomQuestion(state)
        XCTAssertFalse(ui.roomQuestionOpen)
        XCTAssertTrue(state.settings.roomSign)
        XCTAssertEqual(state.settings.roomName, "Mehmet")
        XCTAssertTrue(defaults.bool(forKey: RoomSign.askedKey))
    }

    func testNotAskedWhenRulesDoNotFit() {
        let state = PreviewEngine.sampleState()
        // Bayrak yeri yok (testler, önizleme): hiç sorulmaz.
        let memoryOnly = HomeUIState(skipIntro: true)
        memoryOnly.considerRoomQuestion(state, context: turkey)
        XCTAssertFalse(memoryOnly.roomQuestionOpen)

        let us = RoomQuestionContext(regionCode: "US", systemLanguages: ["en-US"], fullUserName: "John Smith")
        let ui = HomeUIState(skipIntro: true, hintDefaults: suite())
        ui.considerRoomQuestion(state, context: us)
        XCTAssertFalse(ui.roomQuestionOpen, "bölge TR/Arap değil, dil Arapça değil")
        state.settings.targetLanguage = "ar"
        ui.considerRoomQuestion(state, context: us)
        XCTAssertTrue(ui.roomQuestionOpen, "arayüz Arapça")

        // Kurulum bitmeden ve sayfa açıkken sorulmaz.
        let setup = PreviewEngine.sampleState()
        setup.setupStep = .console
        let other = HomeUIState(skipIntro: true, hintDefaults: suite())
        other.considerRoomQuestion(setup, context: turkey)
        XCTAssertFalse(other.roomQuestionOpen)
        let sheet = PreviewEngine.sampleState()
        sheet.activeSheet = .settings
        other.considerRoomQuestion(sheet, context: turkey)
        XCTAssertFalse(other.roomQuestionOpen)
    }

    // MARK: Yerleşim

    func testFontFallbacks() {
        XCTAssertEqual(RoomSignStyle.resolvedName(arabic: true, isAvailable: { _ in true }), "DiwanKufi")
        XCTAssertEqual(RoomSignStyle.resolvedName(arabic: true, isAvailable: { $0 != "DiwanKufi" }), "GeezaPro-Bold")
        XCTAssertEqual(RoomSignStyle.resolvedName(arabic: false, isAvailable: { _ in true }), "DINCondensed-Bold")
        XCTAssertEqual(RoomSignStyle.resolvedName(arabic: false, isAvailable: { $0 != "DINCondensed-Bold" }),
                       "AvenirNextCondensed-HeavyItalic")
        XCTAssertNil(RoomSignStyle.resolvedName(arabic: false, isAvailable: { _ in false }))
    }

    func testSignFitsAboveTV() {
        let names = ["Yunus", "Al", "Muhammed Mustafa", "أحمد", "عبد الرحمن محمد"]
        for geometry in [LivingRoomGeometry.ps5, .xbox] {
            let box = geometry.roomSignBox
            XCTAssertLessThanOrEqual(box.maxY, geometry.tvFrame.minY, "tabela TV'nin üstünde")
            XCTAssertGreaterThanOrEqual(box.minY, -LivingRoomGeometry.roomSignInset, "ayrılan boşluğun içinde")
            XCTAssertLessThan(geometry.tvFrame.maxX + 0, geometry.socket.x, "PS5/priz TV'nin sağında")
            XCTAssertLessThanOrEqual(box.maxX, geometry.tvFrame.maxX)
            for name in names {
                let content = try! XCTUnwrap(RoomSign.text(name: name, uppercaseLanguage: "tr"))
                let size = RoomSignStyle.fontSize(for: content, box: box.size, tvWidth: geometry.tvFrame.width)
                let unit = RoomSignStyle.unitMetrics(for: content)
                XCTAssertGreaterThan(size, 20, name)
                XCTAssertLessThanOrEqual(size * unit.width, box.width + 0.5, "\(name) taşmıyor")
                XCTAssertLessThanOrEqual(size * unit.height, box.height + 0.5, "\(name) yüksekliğe sığıyor")
            }
            // Örnek ad TV'nin ~%40'ı.
            let yunus = RoomSign.text(name: "Yunus", uppercaseLanguage: "tr")!
            let width = RoomSignStyle.fontSize(for: yunus, box: box.size, tvWidth: geometry.tvFrame.width)
                * RoomSignStyle.unitMetrics(for: yunus).width
            XCTAssertEqual(width / geometry.tvFrame.width, 0.40, accuracy: 0.06)
        }
        // Üst boşlukla sahne yine ayrılan alana sığar; tabela kutusu da (dar ve geniş pencerede).
        for available in [CGSize(width: 992, height: 480), CGSize(width: 992, height: 380), CGSize(width: 1252, height: 700)] {
            let inset = LivingRoomGeometry.roomSignInset
            let s = LivingRoomGeometry.scale(for: available, topInset: inset)
            let geometry = LivingRoomGeometry.ps5
            let top = geometry.viewPoint(CGPoint(x: geometry.roomSignBox.minX, y: geometry.roomSignBox.minY),
                                         in: available, topInset: inset)
            let bottom = geometry.viewPoint(CGPoint(x: 0, y: LivingRoomGeometry.canvas.height), in: available, topInset: inset)
            XCTAssertGreaterThanOrEqual(top.y, -0.5, "\(available)")
            XCTAssertGreaterThanOrEqual(top.x, -0.5, "\(available)")
            XCTAssertLessThanOrEqual(bottom.y, available.height + 0.5, "\(available)")
            XCTAssertLessThanOrEqual(s, 1)
        }
        // Tabela yokken sahne eskisi gibi.
        let plain = CGSize(width: 992, height: 500)
        XCTAssertEqual(LivingRoomGeometry.scale(for: plain), LivingRoomGeometry.scale(for: plain, topInset: 0))
        XCTAssertEqual(LivingRoomGeometry.ps5.origin(in: plain), LivingRoomGeometry.ps5.origin(in: plain, topInset: 0))
    }

    func testRoomStringsExistInAllLanguages() {
        let languages = ["ar", "bn", "en", "fil", "hi", "id", "ja", "ms", "nl", "th", "tr", "ur", "vi"]
        for language in languages {
            for key in ["home.room.question", "home.room.skip"] {
                XCTAssertNotEqual(NinoL10n.string(key, table: "Home", language: language), key, "\(key) \(language)")
            }
            for key in ["settings.room.sign", "settings.room.name", "settings.interface.home"] {
                XCTAssertNotEqual(NinoL10n.string(key, table: "Settings", language: language), key, "\(key) \(language)")
            }
        }
        XCTAssertEqual(NinoL10n.string("home.room.question", table: "Home", language: "tr"), "Oyun odanın adı ne olsun?")
        XCTAssertEqual(SettingsSection.homeScreen.titleKey, "settings.interface.home")
        XCTAssertFalse(SettingsSection.homeScreen.isTuckedAway)
    }

    // MARK: Ekran görüntüleri

    private func homeState(name: String, language: String = "tr", translating: Bool,
                           console: MacSettings.GameConsole = .ps5) -> AppState {
        let state = PreviewEngine.sampleState()
        state.settings.targetLanguage = language
        state.settings.gameConsole = console
        state.settings.roomSign = true
        state.settings.roomName = name
        state.version = AppVersionInfo(short: "V4.5", full: "4.5.0")
        if translating {
            state.translation = .on
            state.source = .ps5(.streaming)
            state.connectedDisplays = 1
        }
        if console == .xbox {
            state.settings.videoSource = .window
            state.source = .window(.reading(appName: "Xbox"))
            state.xboxStep = .waitingForWindow
        }
        return state
    }

    private func shot(_ state: AppState, _ name: String, ui: HomeUIState? = nil,
                      size: CGSize = CGSize(width: 1040, height: 720), scheme: ColorScheme = .dark) throws {
        try render(MainWindowView(state: state, ui: ui ?? HomeUIState(skipIntro: true)), size: size, scheme: scheme,
                   locale: MainWindowView.interfaceLanguage(for: state.settings.targetLanguage), name: name)
    }

    func testSnapshots() throws {
        try shot(homeState(name: "Yunus", translating: true), "room-sign-tr-on")
        try shot(homeState(name: "Yunus", translating: false), "room-sign-tr-off")
        try shot(homeState(name: "Yunus", translating: true), "room-sign-tr-on-light", scheme: .light)
        try shot(homeState(name: "أحمد", language: "ar", translating: true), "room-sign-ar-on")
        try shot(homeState(name: "أحمد", language: "ar", translating: false), "room-sign-ar-off")
        try shot(homeState(name: "Muhammed Mustafa", translating: true), "room-sign-long-16")
        // En dar pencere ve üstte güncelleme şeridi (sahne en küçük): tabela TV'nin üstünde kalır, şeritle ve PS5'le
        // çakışmaz.
        let narrow = homeState(name: "Muhammed Mustafa", translating: true)
        narrow.update = .available(version: "4.6.0")
        try shot(narrow, "room-sign-narrow", size: CGSize(width: NinoSize.windowWidth, height: NinoSize.windowHeight))
        let banner = homeState(name: "Yunus", translating: true)
        banner.update = .available(version: "4.6.0")
        try shot(banner, "room-sign-update-banner")
        try shot(homeState(name: "Yunus", translating: true), "room-sign-wide", size: CGSize(width: 1300, height: 900))
        try shot(homeState(name: "Yunus", translating: true, console: .xbox), "room-sign-xbox")

        // Yakın görünüş: örnek görsellerle (secenekler.png 3. tarz, arapca.png Kufi) aynı ölçekte, koyu duvarda.
        for (name, file) in [("Yunus", "tr"), ("أحمد", "ar")] {
            for lit in [true, false] {
                let content = try XCTUnwrap(RoomSign.text(name: name, uppercaseLanguage: "tr"))
                let box = CGRect(x: 165, y: 30, width: 1270, height: 120)
                let view = ZStack(alignment: .topLeading) {
                    LinearGradient(colors: [Color(red: 0.05, green: 0.17, blue: 0.36), Color(red: 0.03, green: 0.05, blue: 0.12)],
                                   startPoint: .top, endPoint: .bottom)
                    RoomSignView(content: content, lit: lit, box: box, tvWidth: 1270)
                }
                try render(view, size: CGSize(width: 1600, height: 200), scheme: .dark, locale: "tr",
                           name: "room-sign-closeup-\(file)-\(lit ? "on" : "off")")
            }
        }

        // Koyu duvarda TV ve LED ışıklarıyla birlikte (gerçek uygulamadaki gibi; örnek: secenekler.png 3. tarz).
        for (lit, pool) in [(true, false), (true, true), (false, false)] {
            let geometry = LivingRoomGeometry.ps5
            let inset = LivingRoomGeometry.roomSignInset
            let content = try XCTUnwrap(RoomSign.text(name: "Yunus", uppercaseLanguage: "tr"))
            let view = ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.05, green: 0.17, blue: 0.36), Color(red: 0.03, green: 0.05, blue: 0.12)],
                               startPoint: .top, endPoint: .bottom)
                ZStack(alignment: .topLeading) {
                    LEDLights(geometry: geometry, lit: lit, poolGame: pool)
                    Rectangle().fill(Color(red: 0.12, green: 0.08, blue: 0.25))
                        .frame(width: geometry.tvFrame.width, height: geometry.tvFrame.height)
                        .offset(x: geometry.tvFrame.minX, y: geometry.tvFrame.minY)
                    RoomSignView(content: content, lit: lit, box: geometry.roomSignBox, tvWidth: geometry.tvFrame.width)
                }
                .frame(width: LivingRoomGeometry.canvas.width, height: LivingRoomGeometry.canvas.height, alignment: .topLeading)
                .offset(y: inset)
                .frame(width: LivingRoomGeometry.canvas.width, height: 420, alignment: .topLeading)
            }
            .frame(width: LivingRoomGeometry.canvas.width, height: 420, alignment: .topLeading)
            .clipped()
            try render(view, size: CGSize(width: LivingRoomGeometry.canvas.width, height: 420), scheme: .dark, locale: "tr",
                       name: "room-sign-wall-\(lit ? (pool ? "gta" : "on") : "off")")
        }

        // Açık duvarda (açık görünüm): koyu tonlar, görünür ışıma, soluk hâl %60.
        for lit in [true, false] {
            let geometry = LivingRoomGeometry.ps5
            let inset = LivingRoomGeometry.roomSignInset
            let content = try XCTUnwrap(RoomSign.text(name: "Yunus", uppercaseLanguage: "tr"))
            let view = ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.86, green: 0.90, blue: 0.97), Color(red: 0.80, green: 0.84, blue: 0.92)],
                               startPoint: .top, endPoint: .bottom)
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(Color.black)
                        .frame(width: geometry.tvFrame.width, height: geometry.tvFrame.height)
                        .offset(x: geometry.tvFrame.minX, y: geometry.tvFrame.minY)
                    RoomSignView(content: content, lit: lit, box: geometry.roomSignBox, tvWidth: geometry.tvFrame.width)
                }
                .frame(width: LivingRoomGeometry.canvas.width, height: LivingRoomGeometry.canvas.height, alignment: .topLeading)
                .offset(y: inset)
                .frame(width: LivingRoomGeometry.canvas.width, height: 420, alignment: .topLeading)
            }
            .frame(width: LivingRoomGeometry.canvas.width, height: 420, alignment: .topLeading)
            .clipped()
            try render(view, size: CGSize(width: LivingRoomGeometry.canvas.width, height: 420), scheme: .light, locale: "tr",
                       name: "room-sign-wall-light-\(lit ? "on" : "off")")
        }
        XCTAssertEqual(RoomSignStyle.unlitOpacity, 0.35, "koyu görünüm değişmez")
        XCTAssertEqual(RoomSignStyle.lightUnlitOpacity, 0.60)

        for language in ["tr", "ar"] {
            let state = PreviewEngine.sampleState()
            state.settings.targetLanguage = language
            state.version = AppVersionInfo(short: "V4.5", full: "4.5.0")
            let ui = HomeUIState(skipIntro: true)
            ui.showRoomQuestion(draft: language == "ar" ? "أحمد" : "Yunus")
            try shot(state, "room-question-\(language)", ui: ui, scheme: .light)
            try shot(state, "room-question-\(language)-dark", ui: ui)
        }

        for (language, name) in [("tr", "Yunus"), ("ar", "أحمد")] {
            let state = homeState(name: name, language: language, translating: false)
            let size = SettingsView.size
            for scheme in [ColorScheme.light, .dark] {
                try render(SettingsView(state: state, ui: SettingsUIState(section: .homeScreen), size: size),
                           size: size, scheme: scheme, locale: language,
                           name: "room-settings-\(language)-\(scheme == .dark ? "dark" : "light")")
            }
            try render(SettingsView(state: state, ui: SettingsUIState(), size: CGSize(width: size.width, height: 1100)),
                       size: CGSize(width: size.width, height: 1100), scheme: .light, locale: language,
                       name: "room-settings-list-\(language)")
        }
    }

    private func render<V: View>(_ view: V, size: CGSize, scheme: ColorScheme, locale: String, name: String) throws {
        let content = view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, scheme)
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
