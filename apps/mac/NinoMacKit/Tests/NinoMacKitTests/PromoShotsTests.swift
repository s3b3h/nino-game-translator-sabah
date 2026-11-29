// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI
import XCTest
@testable import NinoMacKit

/// Tanıtım görüntüleri (Türkçe ve Arapça arayüz). Yalnız `NINO_PROMO=<klasör>` verilince çalışır; `<klasör>/tr` ve
/// `<klasör>/ar` içine pencere içeriğini (gölgesiz, köşeleri yuvarlak) yazar. Sahte motor ve örnek durum: gerçek
/// uygulama açılmaz, port, ayar ya da kasa kullanılmaz.
@MainActor
final class PromoShotsTests: XCTestCase {
    private var engines: [PreviewEngine] = []

    func testPromoShots() async throws {
        guard let out = ProcessInfo.processInfo.environment["NINO_PROMO"] else {
            throw XCTSkip("NINO_PROMO verilmedi")
        }
        for language in ["tr", "ar"] {
            let folder = URL(fileURLWithPath: out).appendingPathComponent(language, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try await shots(language: language, folder: folder)
        }
    }

    private func state(_ language: String) -> AppState {
        let state = PreviewEngine.sampleState()
        state.settings.targetLanguage = language
        state.version = AppVersionInfo(short: "V4.5.5", full: "4.5.5")
        engines.append(PreviewEngine(state: state))
        return state
    }

    private func shots(language: String, folder: URL) async throws {
        let ar = language == "ar"

        // 1. Ana ekran: çeviri açık, GTA 6 tanındı, TV'de çeviri.
        let home = state(language)
        home.translation = .on
        home.source = .ps5(.streaming)
        home.connectedDisplays = 1
        // Toplam indirme: canlı değer `NINO_PROMO_DOWNLOADS` ile verilir (test ağa çıkmaz).
        home.downloadTotal = ProcessInfo.processInfo.environment["NINO_PROMO_DOWNLOADS"].flatMap(Int.init) ?? home.downloadTotal
        home.game = RecognizedGame(id: "gta6", name: "GTA 6", poolFirst: true, evidence: .screen)
        home.lastLine = LiveLine(translated: ar ? "تعال إلى هنا، الآن." : "Buraya gel, hemen.",
                                 source: "Come here, now.", origin: .pack)
        // Fiş balonu soluk değil, tam görünür (geçici ayar alanı; gerçek ayarlara dokunulmaz).
        let suite = "nino-promo-\(UUID().uuidString)"
        let hints = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { hints.removePersistentDomain(forName: suite) }
        try render(MainWindowView(state: home, ui: HomeUIState(skipIntro: true, hintDefaults: hints)),
                   size: CGSize(width: 1040, height: 720), language: language, to: folder, name: "1-ana-ekran")

        // 2. Kurulum: PS5 adımı.
        var settings = MacSettings()
        settings.targetLanguage = language
        let setup = AppState(settings: settings)
        setup.version = AppVersionInfo(short: "V4.5.5", full: "4.5.5")
        engines.append(PreviewEngine(state: setup))
        SetupFlow.chooseConsole(.ps5, setup)
        try render(MainWindowView(state: setup, ui: HomeUIState(skipIntro: true)),
                   size: CGSize(width: 1040, height: 720), language: language, to: folder, name: "2-kurulum")

        // 3–5. Ayarlar: bağlantı, liste, altyazının görünüşü.
        let pages: [(String, SettingsSection?)] = [("3-baglanti", .connection), ("4-ayarlar", nil),
                                                   ("5-altyazi-gorunusu", .appearance)]
        for (name, section) in pages {
            let s = state(language)
            s.settingsStatus.networkAddress = "192.168.0.42"
            s.translation = .on
            s.source = .ps5(.streaming)
            s.connectedDisplays = 1
            let size = CGSize(width: SettingsView.size.width, height: section == nil ? 900 : SettingsView.size.height)
            try render(SettingsView(state: s, ui: SettingsUIState(section: section), size: size),
                       size: size, language: language, to: folder, name: name)
        }

        // 6. Nino'ya Sor.
        let ask = state(language)
        let chat = ask.sheetsStatus.chat
        let question = ar ? "الترجمة لا تظهر على التلفاز" : "TV'de altyazı çıkmıyor"
        let reply = ar
            ? "أي تلفاز تستخدم؟\n\n1. تلفاز Samsung\n2. تلفاز LG\n3. Android TV / Google TV\n4. شاشة كمبيوتر"
            : "Hangi TV'yi kullanıyorsunuz?\n\n1. Samsung TV\n2. LG TV\n3. Android TV / Google TV\n4. Bilgisayar monitörü"
        let options = ar ? ["تلفاز Samsung", "تلفاز LG", "Android TV / Google TV", "شاشة كمبيوتر"]
            : ["Samsung TV", "LG TV", "Android TV / Google TV", "Bilgisayar monitörü"]
        chat.send(text: question) { _ in .success(AssistantReply(text: reply, reportID: nil, options: options)) }
        await chat.waitForReply()
        try render(AskNinoSheet(state: ask), size: CGSize(width: 540, height: 660), language: language, to: folder,
                   name: "6-ninoya-sor")

        // 7. Altyazı bu Mac'in ekranında: oyun görüntüsünün üstünde, önceki satır soluk üstte.
        let overlay = state(language)
        overlay.translation = .on
        overlay.source = .ps5(.streaming)
        overlay.settings.output = .computer
        let stack = SubtitleStack()
        stack.push(ar ? "شخص ما أخبرني، لكنني لا أتذكر." : "Biri söyledi ama hatırlamıyorum.", stackPrevious: true)
        stack.push(ar ? "تعال إلى هنا، الآن." : "Buraya gel, hemen.", stackPrevious: true)
        let backdrop = LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.24), Color(red: 0.32, green: 0.22, blue: 0.18),
                                               Color(red: 0.12, green: 0.10, blue: 0.14)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)
        try render(SubtitleOverlayContent(state: overlay, stack: stack, mover: nil).background(backdrop),
                   size: CGSize(width: 1040, height: 585), language: language, to: folder, name: "7-altyazi-ekrani")
    }

    private func render<V: View>(_ view: V, size: CGSize, language: String, to folder: URL, name: String) throws {
        let content = view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .dark)
            .environment(\.locale, Locale(identifier: language))
            .environment(\.layoutDirection, NinoL10n.isRightToLeft(languageCode: language) ? .rightToLeft : .leftToRight)
            .environment(\.ninoStaticRendering, true)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = false
        renderer.proposedSize = ProposedViewSize(size)
        let image = try XCTUnwrap(renderer.nsImage, "\(name) çizilemedi")
        let png = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation))?
            .representation(using: .png, properties: [:]))
        try png.write(to: folder.appendingPathComponent(name + ".png"))
    }
}
