// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// IP adresi ve sayı kodu girişi. Türkçe/Arapça bölgede ondalık klavye noktası yerine virgül (ya da "٫") gösterir;
/// Arapça klavye "٠-٩" rakamlarını yazar. 4.5.x'te IP alanına "192,168,1,20" yazılıyor, PS5'e bağlanılamıyordu;
/// kod alanları da Arapça rakamları siliyordu.
enum AddressInput {
    /// Arapça ve Farsça rakamları Latin rakama çevirir.
    static func latinDigits(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { s -> Unicode.Scalar in
            switch s.value {
            case 0x0660...0x0669: return Unicode.Scalar(0x30 + s.value - 0x0660)!
            case 0x06F0...0x06F9: return Unicode.Scalar(0x30 + s.value - 0x06F0)!
            default: return s
            }
        }))
    }

    /// IP/adres alanı: rakamlar Latin, virgül ve Arapça ayıraçlar nokta olur.
    static func address(_ text: String) -> String {
        var out = latinDigits(text)
        for sep in [",", "\u{066B}", "\u{066C}", "\u{060C}"] {
            out = out.replacingOccurrences(of: sep, with: ".")
        }
        return out
    }

    /// Sayı kodu: yalnız rakamlar (Arapça rakamlar da), en çok `limit` hane.
    static func digits(_ text: String, limit: Int) -> String {
        String(latinDigits(text).filter { $0.isASCII && $0.isNumber }.prefix(limit))
    }
}

extension View {
    /// Adres alanı: nokta tuşu olan klavye ve yazılanın düzeltilmesi.
    func addressInput(_ text: Binding<String>) -> some View {
        keyboardType(.numbersAndPunctuation)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onChange(of: text.wrappedValue) { _, new in
                let fixed = AddressInput.address(new)
                if fixed != new { text.wrappedValue = fixed }
            }
    }
}
