// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import XCTest
@testable import Nino

/// Çevirinin TV'deki yeri ve "önceki satırları üstte tut": kayıt, kural ve TV'ye giden görünüş mesajı.
final class StyleSettingsTests: XCTestCase {
    func testPlacementAndStackRoundTrip() throws {
        var s = AppSettings()
        s.style.setPlacement("above")
        s.style.background = 30
        s.style.stackPrevious = false
        let back = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.style.placement, "above")
        XCTAssertEqual(back.style.background, 30, "Üstte/Altta'da açık arka plan kalır")
        XCTAssertFalse(back.style.stackPrevious)
    }

    func testDefaultsAndUnknownValues() throws {
        let d = try JSONDecoder().decode(SubtitleStyle.self, from: Data("{}".utf8))
        XCTAssertEqual(d.placement, "cover")
        XCTAssertTrue(d.stackPrevious)
        let bad = try JSONDecoder().decode(SubtitleStyle.self, from: Data(#"{"placement":"side","background":20}"#.utf8))
        XCTAssertEqual(bad.placement, "cover")
        XCTAssertEqual(bad.background, 100, "Üzerine'de arka plan %60'ın altında kalmaz")
    }

    func testCoverForcesDarkBackground() {
        var st = SubtitleStyle()
        st.setPlacement("below")
        st.background = 20
        st.setPlacement("cover")
        XCTAssertEqual(st.background, 100)
        st.background = 75
        st.setPlacement("fixed")
        st.setPlacement("cover")
        XCTAssertEqual(st.background, 75, "zaten %60 ve üstündeyse dokunulmaz")
        st.setPlacement("nowhere")
        XCTAssertEqual(st.placement, "cover", "bilinmeyen değer yok sayılır")
    }

    func testStylePayloadCarriesPlacementAndStack() {
        var st = SubtitleStyle()
        st.setPlacement("below")
        st.stackPrevious = false
        let fields = st.ninoStyle.fields
        XCTAssertEqual(fields["placement"] as? String, "below")
        XCTAssertEqual(fields["stackPrevious"] as? Bool, false)
        st.setPlacement("fixed")
        st.stackPrevious = true
        XCTAssertEqual(st.ninoStyle.fields["placement"] as? String, "fixed")
        XCTAssertEqual(st.ninoStyle.fields["stackPrevious"] as? Bool, true)
    }
}
