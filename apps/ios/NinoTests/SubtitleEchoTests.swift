// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
@testable import Nino

/// Altyazı satırının ekran öğesi (kart, köşe, görev şeridi, ipucu) olarak ikinci kez çizilmemesi
/// (24 Kasım çift altyazı bildirimleri, GTA 6: f4da6dcb, e2022065).
final class SubtitleEchoTests: XCTestCase {
    func testSameLineAsSubtitleIsEcho() {
        var e = SubtitleEcho()
        e.note("Even if you're not a member yet, you still get a Manifestick", at: 1_000)
        // Aynısı, parçası, farklı okunuşu (OCR farkı) ve büyük/küçük harf farkı yankıdır.
        XCTAssertTrue(e.echoes("Even if you're not a member yet, you still get a Manifestick", now: 1_500))
        XCTAssertTrue(e.echoes("you still get a Manifestick", now: 1_500))
        XCTAssertTrue(e.echoes("EVEN IF YOURE NOT A MEMBER YET YOU STILL GET A MANIFESTlCK", now: 1_500))
    }

    func testOwnTextIsNotEcho() {
        var e = SubtitleEcho()
        e.note("Bitch, do I look like a cop to you?", at: 0)
        XCTAssertFalse(e.echoes("Open the Manifestick kit", now: 500))
        XCTAssertFalse(e.echoes("Go to the store.", now: 500))
        XCTAssertFalse(e.echoes("cop", now: 500)) // çok kısa kaynak karşılaştırılmaz
    }

    func testOldSubtitlesExpire() {
        var e = SubtitleEcho()
        e.note("Somebody told me, but I don't remember.", at: 0)
        XCTAssertTrue(e.echoes("Somebody told me, but I don't remember.", now: 7_000))
        XCTAssertFalse(e.echoes("Somebody told me, but I don't remember.", now: 9_000))
    }

    func testKeepsSeveralRecentLines() {
        var e = SubtitleEcho()
        e.note("Somebody told me, but I don't remember.", at: 0)
        e.note("Bitch, do I look like a cop to you?", at: 2_000)
        XCTAssertTrue(e.echoes("Somebody told me, but I don't remember.", now: 3_000))
        XCTAssertTrue(e.echoes("do I look like a cop to you", now: 3_000))
    }
}

/// Ana ekran şeridinde ham paket kimliği yerine okunur oyun adı.
final class HomeStripGameNameTests: XCTestCase {
    func testPoolIDBecomesGameName() {
        XCTAssertEqual(TranslationLink.gameName("pool-grand-theft-auto-vi"), "Grand Theft Auto VI")
        XCTAssertEqual(TranslationLink.gameName("pool-the-last-of-us-part-ii"), "The Last of Us Part II")
        XCTAssertEqual(TranslationLink.gameName("GTA 6"), "GTA 6")
        XCTAssertEqual(TranslationLink.gameName("Ghost of Yōtei"), "Ghost of Yōtei")
    }
}

final class HomeStripShortNameTests: XCTestCase {
    func testShortGameName() {
        XCTAssertEqual(TranslationLink.shortGameName("Grand Theft Auto VI"), "GTA VI")
        XCTAssertEqual(TranslationLink.shortGameName("Ghost of Yōtei"), "GOY")
        XCTAssertEqual(TranslationLink.shortGameName("Nino"), "Nino")
        XCTAssertEqual(TranslationLink.shortGameName("Red Dead Redemption 2"), "RDR 2")
    }
}
