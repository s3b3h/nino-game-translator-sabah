// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
@testable import Nino

final class RoomSignTests: XCTestCase {
    func testLatinNameIsUppercaseWithApostropheS() {
        XCTAssertEqual(RoomSign.text(for: "Yunus", turkish: true), "YUNUS'S GAMING ROOM")
        XCTAssertEqual(RoomSign.text(for: "Ali", turkish: false), "ALI'S GAMING ROOM")
    }

    func testTurkishDottedI() {
        XCTAssertEqual(RoomSign.text(for: "ilker", turkish: true), "İLKER'S GAMING ROOM")
    }

    func testArabicNameUsesArabicPattern() {
        XCTAssertEqual(RoomSign.text(for: "أحمد", turkish: false), "غرفة ألعاب أحمد")
        XCTAssertTrue(RoomSign.isArabic("أحمد"))
        XCTAssertFalse(RoomSign.isArabic("Ahmed"))
    }

    func testNameIsTrimmedAndLimitedTo16() {
        XCTAssertEqual(RoomSign.cleaned("  Yunus  "), "Yunus")
        XCTAssertEqual(RoomSign.cleaned(String(repeating: "a", count: 30)).count, RoomSign.maxNameLength)
        XCTAssertEqual(RoomSign.text(for: "   ", turkish: true), "")
    }

    func testAskedOnlyInTurkeyOrArabic() {
        XCTAssertTrue(RoomSign.shouldAsk(region: "TR", languages: ["en-US"]))
        XCTAssertTrue(RoomSign.shouldAsk(region: "SA", languages: ["en"]))
        XCTAssertTrue(RoomSign.shouldAsk(region: "US", languages: ["ar-US"]))
        XCTAssertFalse(RoomSign.shouldAsk(region: "US", languages: ["en-US", "tr"]))
        XCTAssertFalse(RoomSign.shouldAsk(region: nil, languages: ["nl"]))
    }

    func testSuggestionFromDeviceName() {
        XCTAssertEqual(RoomSign.suggestedName(deviceName: "Yunus’un iPhone'u"), "Yunus")
        XCTAssertEqual(RoomSign.suggestedName(deviceName: "Ahmed's iPad"), "Ahmed")
        XCTAssertEqual(RoomSign.suggestedName(deviceName: "iPhone"), "")
    }

    func testSettingsKeepSignAndName() throws {
        var s = AppSettings()
        XCTAssertFalse(s.roomSign)
        s.roomSign = true
        s.roomName = "Yunus"
        let back = try JSONDecoder().decode(AppSettings.self, from: try XCTUnwrap(s.encoded()))
        XCTAssertEqual(back, s)
        XCTAssertTrue(back.roomSign)
        XCTAssertEqual(back.roomName, "Yunus")
    }

    func testOldSettingsWithoutSignDecode() throws {
        let back = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"targetLanguage":"tr"}"#.utf8))
        XCTAssertFalse(back.roomSign)
        XCTAssertEqual(back.roomName, "")
    }
}
