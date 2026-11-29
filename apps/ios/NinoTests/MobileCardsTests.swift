// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import XCTest
@testable import Nino

/// Yatay altyazı ekranındaki sade kutular: TV'ye giden ekran öğelerinden çıkarılır.
final class MobileCardsTests: XCTestCase {
    typealias E = GameReading.ScreenElement

    private func box(_ l: Double, _ t: Double, _ r: Double, _ b: Double) -> GameReading.Box { .init(left: l, top: t, right: r, bottom: b) }

    private var phonePanel: [E] {
        var back = E.Style(lineHeight: 0.02)
        back.backdrop = true
        return [
            E(kind: .phone, id: "00-zemin", box: box(0.6, 0.1, 0.95, 0.9), text: "", style: back),
            E(kind: .phone, id: "01-baslik", box: box(0.74, 0.12, 0.81, 0.15), text: "Dunk"),
            E(kind: .phone, id: "03", box: box(0.80, 0.40, 0.94, 0.45), text: "Selam Dunk. Olur."),
            E(kind: .phone, id: "02", box: box(0.61, 0.20, 0.86, 0.26), text: "Selam kanka."),
        ]
    }

    func testPhonePanelBecomesChat() {
        let card = MobileCards.phoneCard(phonePanel)
        guard case let .phone(title, bubbles)? = card else { return XCTFail("telefon kutusu") }
        XCTAssertEqual(title, "Dunk")
        XCTAssertEqual(bubbles.map(\.text), ["Selam kanka.", "Selam Dunk. Olur."], "yukarıdan aşağı")
        XCTAssertEqual(bubbles.map(\.outgoing), [false, true], "sağdaki balon giden")
    }

    func testAtMostTwoBoxesNewestFirstAndHintsSeparate() {
        var order = MobileCardOrder()
        let map = E(kind: .map, id: "kart", box: box(0.6, 0.3, 0.9, 0.5), text: "BAŞLIK\nAçıklama\n→ Hedef")
        let message = E(kind: .messageCard, id: "card", box: box(0.7, 0.1, 0.9, 0.15), text: "Brian: Neredesin?")
        let quest = E(kind: .questStrip, id: "quest", box: box(0.3, 0.88, 0.7, 0.92), text: "Görev ⟦T1⟧",
                      icons: [LinkIcon(id: "T1", name: "dpad-right")])
        order.update(phonePanel)
        order.update(phonePanel + [map])
        order.update(phonePanel + [map, message, quest])
        XCTAssertEqual(order.keys, ["messageCard", "map", "phone"], "en yeni önce")
        let (boxes, hints) = MobileCards.build(phonePanel + [map, message, quest], order: order.keys)
        XCTAssertEqual(boxes.map(\.id), ["messageCard", "map"], "en çok iki kutu, en yeniler")
        XCTAssertEqual(hints.map(\.text), ["Görev ⟦T1⟧"], "görev şeridi ince satır")
        if case let .map(title, body, _) = MobileCards.build([map], order: ["map"]).boxes.first {
            XCTAssertEqual(title, "BAŞLIK")
            XCTAssertEqual(body, ["Açıklama", "→ Hedef"])
        } else {
            XCTFail("harita kartı")
        }
        order.update([quest])
        XCTAssertEqual(order.keys, [], "kaybolan kutu unutulur")
        XCTAssertTrue(MobileCards.build([], order: []).boxes.isEmpty)
    }

    func testSpeakerName() {
        XCTAssertEqual(Speaker.split("KIRK: Skunk ape'i takip ediyorum.")?.0, "KIRK:")
        XCTAssertEqual(Speaker.split("JASON & LUCIA: Hadi.")?.0, "JASON & LUCIA:")
        XCTAssertNil(Speaker.split("Saat 10:30'da gel."), "küçük harfli bölüm ad değil")
        XCTAssertNil(Speaker.split("Dikkat: köprü"), "küçük harfli")
    }

    /// Çıkış TV iken de altyazı telefonun yığınına yazılır (yan çevrilince telefonda görünsün).
    @MainActor
    func testSubtitleReachesPhoneStackWhenOutputIsTV() {
        let suite = "nino-mobile-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let folders = AppFolders(support: FileManager.default.temporaryDirectory, logs: FileManager.default.temporaryDirectory)
        let m = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        m.useOutput(.tv)
        XCTAssertFalse(m.settings.output.showsOnPhone)
        m.handle(.show(ShowPayload(id: 7, text: "KIRK: Takip ediyorum.", source: "KIRK: I'm tracking it.")))
        XCTAssertEqual(m.stack.last?.text, "KIRK: Takip ediyorum.")
    }

    func testOutputChoiceDecodingAndMigration() throws {
        let dec = JSONDecoder()
        XCTAssertEqual(try dec.decode(AppSettings.self, from: Data(#"{"output":"both"}"#.utf8)).output, .both)
        XCTAssertEqual(try dec.decode(AppSettings.self, from: Data(#"{"output":"computer"}"#.utf8)).output, .computer)
        XCTAssertEqual(try dec.decode(AppSettings.self, from: Data(#"{"output":"tv"}"#.utf8)).output, .tv)
        XCTAssertEqual(try dec.decode(AppSettings.self, from: Data("{}".utf8)).output, .both, "varsayılan İkisi de")
        XCTAssertFalse(SubtitleOutputTarget.tv.showsSideways)
        XCTAssertTrue(SubtitleOutputTarget.both.showsSideways)
        XCTAssertTrue(SubtitleOutputTarget.computer.showsSideways)
        XCTAssertFalse(SubtitleOutputTarget.both.showsOnPhone, "İkisi de TV'ye de gönderir")
    }

    @MainActor
    func testOldTVOnlyChoiceMovesToBothOnce() {
        let suite = "nino-output-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var s = AppSettings()
        s.output = .tv
        s.save(to: defaults)
        let folders = AppFolders(support: FileManager.default.temporaryDirectory, logs: FileManager.default.temporaryDirectory)
        let first = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        XCTAssertEqual(first.settings.output, .both, "eski yalnız TV bir kez İkisi de olur")
        XCTAssertEqual(AppSettings.load(from: defaults).output, .both, "kalıcı")
        var chosen = AppSettings.load(from: defaults)
        chosen.output = .tv
        chosen.save(to: defaults)
        let second = AppModel(store: MemoryStore(), defaults: defaults, folders: folders, ephemeral: true)
        XCTAssertEqual(second.settings.output, .tv, "kullanıcının sonradan seçtiği TV korunur")
    }

    /// TV'ye giden `show` Mac ile aynı: konuşan adı ayrı alanda, metin adsız.
    func testSpeakerGoesSeparatelyLikeMac() {
        let r = ReadingSession.splitSpeaker("KIRK: Takip ediyorum.", source: "KIRK: I'm tracking it.", showSpeakerNames: true)
        XCTAssertEqual(r.speaker, "KIRK")
        XCTAssertEqual(r.text, "Takip ediyorum.")
        XCTAssertNil(ReadingSession.splitSpeaker("KIRK: Takip.", source: "KIRK: Track.", showSpeakerNames: false).speaker,
                     "ayar kapalıysa ad gönderilmez")
        XCTAssertNil(ReadingSession.splitSpeaker("Takip ediyorum.", source: "I'm tracking it.", showSpeakerNames: true).speaker)
    }

    func testHintLineIsLargeAndBold() {
        XCTAssertEqual(MobileHintsView.size(subtitleSize: 36), 24, "altyazının ~%68'i")
        XCTAssertEqual(MobileHintsView.size(subtitleSize: 20), 20, "en az 20 pt")
    }

    func testPlainDropsAccentAndIconMarks() {
        XCTAssertEqual(IconText.plain("⟦Tom⟧ geldi"), "Tom geldi")
        XCTAssertEqual(IconText.plain("⟦T1⟧ basılı tut"), "basılı tut")
        XCTAssertEqual(IconText.plain("BuckMe’yi aç"), "BuckMe’yi aç")
    }

    func testPreviousLineRuleMatchesTVPage() {
        XCTAssertEqual(SubtitleScreen.maxLines, 3)
        XCTAssertEqual(SubtitleScreen.previousScale, 0.8)
        XCTAssertEqual(SubtitleScreen.oldestOpacity, 0.6)
    }
}
