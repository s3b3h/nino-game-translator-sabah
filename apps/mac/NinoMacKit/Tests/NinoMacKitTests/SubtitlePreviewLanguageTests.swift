// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
@testable import NinoMacKit

/// "Altyazının görünüşü" önizlemesinin örnek altyazısı çeviri dilindedir (Arapçada Türkçe görünüyordu).
final class SubtitlePreviewLanguageTests: XCTestCase {
    func testEveryInterfaceLanguageHasAllDemoLines() {
        for language in MainWindowView.supportedLanguages where language != "en" {
            let texts = SubtitlePreview.demoTranslations[language]
            XCTAssertEqual(texts?.count, SubtitlePreview.demoLines.count, language)
            XCTAssertFalse(texts?.contains { $0.isEmpty } ?? true, language)
        }
    }

    func testDemoLineFollowsTargetLanguage() {
        XCTAssertEqual(SubtitlePreview.demoLines(for: "tr").first?.translated, "Bu kasabaya birinin göz kulak olması lazım.")
        XCTAssertEqual(SubtitlePreview.demoLines(for: "ar").first?.translated, "لا بد أن يراقب أحدٌ هذه البلدة.")
        XCTAssertEqual(SubtitlePreview.demoLines(for: "ja").first?.translated, "誰かがこの町を見張らないと。")
        XCTAssertEqual(SubtitlePreview.demoLines(for: "tl").first?.translated, "Kailangang may magbantay sa bayang ito.")
        // Bilinmeyen dil ve İngilizce: Türkçe değil, İngilizce.
        XCTAssertEqual(SubtitlePreview.demoLines(for: "xx").first?.translated, "Someone has to keep an eye on this town.")
        XCTAssertEqual(SubtitlePreview.demoLines(for: "en").map(\.source), SubtitlePreview.demoLines.map(\.source))
    }
}
