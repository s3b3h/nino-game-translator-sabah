// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
@testable import Nino

/// 4.5.x: Türkçe/Arapça ondalık klavye IP'ye virgül yazıyordu, PS5'e bağlanılmıyordu.
final class AddressInputTests: XCTestCase {
    func testCommaBecomesDot() {
        XCTAssertEqual(AddressInput.address("192,168,0,110"), "192.168.0.110")
    }

    func testArabicDigitsAndSeparator() {
        XCTAssertEqual(AddressInput.address("١٩٢٫١٦٨٫٠٫١١٠"), "192.168.0.110")
        XCTAssertEqual(AddressInput.address("۱۹۲،۱۶۸،۰،۵"), "192.168.0.5")
        XCTAssertEqual(AddressInput.address("192.168.0.110:5555"), "192.168.0.110:5555")
    }

    func testCodeKeepsArabicDigits() {
        XCTAssertEqual(AddressInput.digits("١٢٣٤٥٦٧٨٩", limit: 8), "12345678")
        XCTAssertEqual(AddressInput.digits("12-34", limit: 4), "1234")
    }

    func testCleanAddressAcceptsCommaAndArabic() {
        XCTAssertEqual(Displays.cleanAddress("192,168,0,110"), "192.168.0.110")
        XCTAssertEqual(Displays.cleanAddress("١٩٢٫١٦٨٫٠٫١١٠"), "192.168.0.110")
    }
}
