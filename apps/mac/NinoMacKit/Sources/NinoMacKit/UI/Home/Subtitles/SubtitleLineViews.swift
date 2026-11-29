// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

// Altyazı satırının çizimi (ana-ekran.md §9, §11.3, §12). TV'deki satır, canlı TV, ekran dışı pencere,
// yayın penceresi ve Ayarlar'daki önizlemeler bunu kullanır. Yön arayüzden değil yazının kendisinden gelir.

public enum SubtitleText {
    /// Arap harfli metinde her paragrafın başına görünmez sağdan sola işareti (U+200F) konur.
    public static func directional(_ text: String) -> String {
        guard text.containsArabicScript else { return text }
        return text.components(separatedBy: "\n").map { "\u{200F}" + $0 }.joined(separator: "\n")
    }

    public static func direction(of text: String) -> LayoutDirection {
        text.containsArabicScript ? .rightToLeft : .leftToRight
    }

    /// Klasik satırın bölünmesi: en çok 3 satıra dengeli (satır başına 42 karakter hedefi). Konuşmacı adı
    /// ("ARTHUR:") sonraki sözcükle birlikte tutulur. 3 satıra sığmazsa küçültme oranı (en az 0,75) döner.
    /// Satır sonu içeren ya da 42 karakterden kısa metin olduğu gibi kalır.
    public static func balancedLines(_ text: String, target: Int = 42) -> (text: String, shrink: CGFloat) {
        if text.contains("\n") { return (text, 1) }
        if text.containsCJK { return balancedCJK(text, target: target) }
        if text.count <= target { return (text, 1) }
        var words: [String] = []
        let raw = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        var index = 0
        while index < raw.count {
            if index == 0, raw[index].hasSuffix(":"), raw.count > 1 {
                words.append(raw[0] + " " + raw[1])
                index = 2
            } else {
                words.append(raw[index])
                index += 1
            }
        }
        let lineCount = min(3, Int((Double(text.count) / Double(target)).rounded(.up)))
        let perLine = Double(text.count) / Double(lineCount)
        var lines: [String] = []
        var current = ""
        for word in words {
            let candidate = current.isEmpty ? word : current + " " + word
            if !current.isEmpty, Double(candidate.count) > perLine * 1.08, lines.count < lineCount - 1 {
                lines.append(current)
                current = word
            } else {
                current = candidate
            }
        }
        lines += current.isEmpty ? [] : [current]
        let longest = lines.map(\.count).max() ?? 0
        let shrink = longest > target ? max(0.75, CGFloat(target) / CGFloat(longest)) : 1
        return (lines.joined(separator: "\n"), shrink)
    }

    /// Japonca (boşluksuz) satırın bölünmesi: tam genişlikli karakter 2 sayılır, karakter sınırından bölünür.
    /// Kapanış işareti (、。」ー ゃ…) satır başına, açılış işareti satır sonuna düşmez; Latin harf/rakam dizisi
    /// (aradaki boşluk dahil: "Remote Play") ve ⟦…⟧ tuş simgesi bölünmez. 、。！？ sonrası bölme yeğlenir.
    static func balancedCJK(_ text: String, target: Int) -> (text: String, shrink: CGFloat) {
        let chars = Array(text)
        let widths = chars.map { $0.isWideCJK ? 2 : 1 }
        let total = widths.reduce(0, +)
        if total <= target || chars.count < 2 { return (text, 1) }
        let noStart: Set<Character> = ["、", "。", "，", "．", "！", "？", "!", "?", ",", ".", "」", "』", "）", ")", "】", "〕",
                                       "ー", "…", "・", "：", ":", "ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "っ", "ゃ", "ゅ", "ょ",
                                       "ゎ", "ァ", "ィ", "ゥ", "ェ", "ォ", "ッ", "ャ", "ュ", "ョ", "ヮ", "ヵ", "ヶ", "々", "〜", "～", "⟧"]
        let noEnd: Set<Character> = ["「", "『", "（", "(", "【", "〔", "⟦"]
        let soft: Set<Character> = ["、", "。", "！", "？", "!", "?", "，"]
        // Tuş simgesinin içi bölünmez.
        var inside = [Bool](repeating: false, count: chars.count + 1)
        var depth = 0
        for (i, c) in chars.enumerated() {
            if c == "⟦" { depth += 1 } else if c == "⟧" { depth = max(0, depth - 1) }
            inside[i + 1] = depth > 0
        }
        // Konuşmacı etiketinin ("アーサー：") hemen ardından bölünmez.
        let firstColon = chars.prefix(16).firstIndex { $0 == "：" || $0 == ":" }
        func canBreak(_ i: Int) -> Bool {
            let prev = chars[i - 1], next = chars[i]
            if inside[i] || noStart.contains(next) || noEnd.contains(prev) { return false }
            if let firstColon, i == firstColon + 1 { return false }
            return prev.isWideCJK || next.isWideCJK
        }
        let cuts = (1..<chars.count).filter(canBreak)
        guard !cuts.isEmpty else { return (text, max(0.75, CGFloat(target) / CGFloat(total))) }
        var prefix = [0]
        for w in widths { prefix.append(prefix.last! + w) }
        let lineCount = min(3, Int((Double(total) / Double(target)).rounded(.up)))
        // En uzun satır kısa olsun; noktalama sonrası her kesme 3 birim kazanç; eşitlikte kareler toplamı.
        var best: (score: Int, squares: Int, cuts: [Int])?
        func consider(_ chosen: [Int]) {
            let edges = [0] + chosen + [chars.count]
            var longest = 0, squares = 0
            for k in 0..<(edges.count - 1) {
                let w = prefix[edges[k + 1]] - prefix[edges[k]]
                longest = max(longest, w)
                squares += w * w
            }
            let score = longest - 3 * chosen.filter { soft.contains(chars[$0 - 1]) }.count
            if best == nil || score < best!.score || (score == best!.score && squares < best!.squares) {
                best = (score, squares, chosen)
            }
        }
        if lineCount >= 3, cuts.count >= 2 {
            for a in 0..<(cuts.count - 1) { for b in (a + 1)..<cuts.count { consider([cuts[a], cuts[b]]) } }
        } else {
            for c in cuts { consider([c]) }
        }
        let edges = [0] + (best?.cuts ?? []) + [chars.count]
        let lines = (0..<(edges.count - 1)).map {
            String(chars[edges[$0]..<edges[$0 + 1]]).trimmingCharacters(in: .whitespaces)
        }
        let longest = lines.map { $0.reduce(0) { $0 + ($1.isWideCJK ? 2 : 1) } }.max() ?? 0
        let shrink = longest > target ? max(0.75, CGFloat(target) / CGFloat(longest)) : 1
        return (lines.joined(separator: "\n"), shrink)
    }

    /// Kana içeren metin Japonca dizilir (Çince glif biçimlerine düşmesin).
    static func isJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x31F0...0x31FF).contains($0.value)
            || (0xFF66...0xFF9F).contains($0.value) }
    }
}

extension View {
    /// Japonca altyazıda dizgi dili "ja" (macOS 15+); öbür metinde değişiklik yok.
    @ViewBuilder
    func subtitleTypesetting(_ text: String) -> some View {
        if #available(macOS 15.0, *), SubtitleText.isJapanese(text) {
            self.typesettingLanguage(Locale.Language(identifier: "ja"))
        } else {
            self
        }
    }
}

extension Character {
    /// Tam genişlikli CJK karakteri (kana, kanji, tam genişlikli işaretler).
    var isWideCJK: Bool {
        unicodeScalars.contains { s in
            let v = s.value
            return (0x3000...0x30FF).contains(v) || (0x3400...0x4DBF).contains(v) || (0x4E00...0x9FFF).contains(v)
                || (0xF900...0xFAFF).contains(v) || (0xFF01...0xFF60).contains(v) || (0xFFE0...0xFFE6).contains(v)
                || (0x31F0...0x31FF).contains(v) || (0xAC00...0xD7AF).contains(v)
        }
    }
}

extension String {
    /// Metinde Japonca/Çince/Korece karakter var mı.
    var containsCJK: Bool { contains { $0.isWideCJK } }
}

/// Temalı satır (§12). B yazı boyudur.
public struct ThemedSubtitleLine: View {
    private let text: String
    private let style: SubtitleStyle
    private let size: CGFloat
    private let lineLimit: Int?

    public init(_ text: String, style: SubtitleStyle, size: CGFloat, lineLimit: Int? = 2) {
        self.text = text
        self.style = style
        self.size = size
        self.lineLimit = lineLimit
    }

    private var color: Color {
        style.textColor == .yellow ? NinoFixedColor.subtitleYellow.color : .white
    }

    private var weight: Font.Weight {
        switch style.theme {
        case .minimal: return .medium
        case .contrast, .outline, .cinema: return .bold
        case .classic, .glass: return style.bold ? .bold : .semibold
        }
    }

    private var label: some View { label(color) }

    private func label(_ color: Color) -> some View {
        Text(SubtitleText.directional(text))
            .font(NinoFonts.subtitleFont(style.font, size: size, weight: weight))
            .tracking(NinoFonts.subtitleTracking(style.font, size: size))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .lineLimit(lineLimit)
            .environment(\.layoutDirection, SubtitleText.direction(of: text))
            .subtitleTypesetting(text)
    }

    public var body: some View {
        let b = size
        switch style.theme {
        case .classic:
            label
                .shadow(color: .black.opacity(0.8), radius: 1, y: 1)
                .padding(.horizontal, 0.5 * b)
                .padding(.vertical, 0.2 * b)
                .background(RoundedRectangle(cornerRadius: 0.3 * b, style: .continuous)
                    .fill(Color.black.opacity(Double(style.background) / 100 * 0.85)))
        case .cinema:
            label
                .shadow(color: .black, radius: 0.08 * b, y: 0.04 * b)
                .shadow(color: .black.opacity(0.9), radius: 0.3 * b)
        case .minimal:
            label
                .shadow(color: .black.opacity(0.9), radius: 0.06 * b, y: 1)
                .shadow(color: .black.opacity(0.5), radius: 0.25 * b)
        case .glass:
            let blue = NinoRGB(0.18, 0.55, 1.0)
            let shape = RoundedRectangle(cornerRadius: 0.45 * b, style: .continuous)
            label
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .padding(.horizontal, 0.6 * b)
                .padding(.vertical, 0.25 * b)
                .background(shape.fill(NinoRGB(0.024, 0.047, 0.118).color(opacity: 0.86)))
                .overlay(shape.strokeBorder(blue.color(opacity: 0.45), lineWidth: max(1, 0.045 * b)))
                .shadow(color: blue.color(opacity: 0.25), radius: 0.4 * b)
        case .contrast:
            label
                .padding(.horizontal, 0.45 * b)
                .padding(.vertical, 0.18 * b)
                .background(RoundedRectangle(cornerRadius: 0.12 * b, style: .continuous).fill(Color.black))
        case .outline:
            let offset = max(1, 0.07 * b)
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = Double(index) * .pi / 4
                    label(.black)
                        .offset(x: cos(angle) * offset, y: sin(angle) * offset)
                }
                label
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.6), radius: 0.15 * b)
        }
    }
}

/// Klasik satır (§11.3): ekran dışı pencerede "Klasik" tema ya da paragraf, yayın penceresinde her zaman.
public struct ClassicSubtitleLine: View {
    public enum Box: Sendable {
        /// Yarı saydam kutu (ekran dışı pencere): opaklık zemin yüzdesi / 100 (güncel değilse × 0,83).
        case translucent
        /// Yayın penceresi: zemin > 0 ise tam koyu kutu, 0 ise kutu yok.
        case solid
    }

    private let text: String
    private let style: SubtitleStyle
    private let scale: CGFloat
    private let isCurrent: Bool
    private let isParagraph: Bool
    private let box: Box
    private let fade: Double

    /// - Parameters:
    ///   - scale: Ekran yüksekliği / 1080.
    ///   - fade: Yayın penceresinde önceki satırların yazı solukluğu (1 / 0,6 / 0,45).
    public init(_ text: String, style: SubtitleStyle, scale: CGFloat, isCurrent: Bool, isParagraph: Bool = false,
                box: Box = .translucent, fade: Double = 1) {
        self.text = text
        self.style = style
        self.scale = scale
        self.isCurrent = isCurrent
        self.isParagraph = isParagraph
        self.box = box
        self.fade = fade
    }

    public var body: some View {
        let split = SubtitleText.balancedLines(text)
        let size = CGFloat(style.fontSize) * scale * (isCurrent ? 1 : 0.8) * split.shrink
        let color = style.textColor == .yellow ? NinoFixedColor.subtitleYellow.color : Color.white
        let hasBox = box == .translucent || style.background > 0
        let boxOpacity: Double = {
            switch box {
            case .translucent: return Double(style.background) / 100 * (isCurrent ? 1 : 0.83)
            case .solid: return style.background > 0 ? 1 : 0
            }
        }()
        let band = style.backgroundShape == .band
        let corner = band ? 0 : 10 * scale
        let shadowRadius: CGFloat = box == .solid && hasBox ? 0 : 2 * scale
        // Yayın penceresinde Arapça için yön işareti eklenmez.
        let shown = box == .solid ? split.text : SubtitleText.directional(split.text)
        Text(shown)
            .font(.subtitle(style.font, size: size, bold: style.bold))
            .tracking(NinoFonts.subtitleTracking(style.font, size: size))
            .lineSpacing(size * 0.3)
            .foregroundStyle(color.opacity(box == .solid && hasBox ? fade : 1))
            .multilineTextAlignment(isParagraph ? .leading : .center)
            .environment(\.layoutDirection, box == .solid ? .leftToRight : SubtitleText.direction(of: text))
            .subtitleTypesetting(text)
            .shadow(color: shadowRadius > 0 ? .black : .clear, radius: shadowRadius, y: 2 * scale)
            .padding(.vertical, (isCurrent ? 10 : 6) * scale)
            .padding(.horizontal, (isCurrent ? 26 : 20) * scale)
            .frame(maxWidth: band ? .infinity : nil, alignment: isParagraph ? .leading : .center)
            .background(RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Color.black.opacity(boxOpacity)))
    }
}

/// Ek alan kutusu (§11.3): görev, bildirim, telefon çevirisi.
public struct ExtraAreaBox: View {
    private let text: String
    private let style: SubtitleStyle
    private let scale: CGFloat
    private let solid: Bool

    public init(_ text: String, style: SubtitleStyle, scale: CGFloat, solid: Bool = false) {
        self.text = text
        self.style = style
        self.scale = scale
        self.solid = solid
    }

    public var body: some View {
        let scaled = CGFloat(style.fontSize) * scale * 0.55  // ek kutular altyazının yarısından biraz büyük
        let size = scaled < 12 ? 12 : scaled
        Text(SubtitleText.directional(text))
            .font(.subtitle(style.font, size: size, bold: false))
            .foregroundStyle(style.textColor == .yellow ? NinoFixedColor.subtitleYellow.color : Color.white)
            .multilineTextAlignment(.leading)
            .subtitleTypesetting(text)
            .padding(.vertical, 6 * scale)
            .padding(.horizontal, 14 * scale)
            .background(RoundedRectangle(cornerRadius: 8 * scale, style: .continuous)
                .fill(Color.black.opacity(solid ? 1 : 0.85)))
    }
}

/// Tema ve yazı tipi adları (ana-ekran.md §12, tasarim-dili.md §2); Ayarlar'daki seçiciler de kullanır.
public enum SubtitleNames {
    public static func theme(_ theme: SubtitleStyle.Theme, locale: Locale) -> String {
        NinoL10n.string("home.theme.\(theme.rawValue)", table: HomeText.table, locale: locale)
    }

    /// Kısa tarif ("Yarı saydam kutu"…).
    public static func themeDetail(_ theme: SubtitleStyle.Theme, locale: Locale) -> String {
        NinoL10n.string("home.theme.\(theme.rawValue).detail", table: HomeText.table, locale: locale)
    }

    public static func font(_ font: SubtitleStyle.Font, locale: Locale) -> String {
        NinoL10n.string("home.font.\(font.rawValue)", table: HomeText.table, locale: locale)
    }
}
