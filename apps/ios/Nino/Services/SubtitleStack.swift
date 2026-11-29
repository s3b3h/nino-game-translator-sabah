// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

/// Telefonda görünen altyazı satırları ve zamanlamaları.
///
/// - Yeni satır, önceki satır 1,5 sn'den kısa süre önce geldiyse onu üste iter (en çok iki eski satır); değilse eskiler
///   silinir.
/// - Üste itilen satır 1,5 sn görünür, 0,4 sn soluk kalır, sonra kalkar.
/// - "Temizle" gelince satır okunacak kadar görünmediyse o süre dolunca kalkar.
struct SubtitleStack: Equatable {
    struct Line: Identifiable, Equatable {
        let id: Int
        var text: String
        var source: String?
        let shownAt: Date
        /// Üste itildiği an.
        var pushedAt: Date?
        /// Temizlendiyse en geç kalkacağı an.
        var removeAt: Date?
        var fading = false
    }

    static let keepWindow: TimeInterval = 1.5
    static let fadeDuration: TimeInterval = 0.4
    static let maxOld = 2

    private(set) var all: [Line] = []

    /// Okunacak süre: min(5, 2 + uzunluk × 0,06) sn.
    static func readingTime(_ text: String) -> TimeInterval { min(5, 2 + Double(text.count) * 0.06) }

    mutating func show(id: Int, text: String, source: String?, now: Date = Date()) {
        if let i = all.firstIndex(where: { $0.id == id }) {
            all[i].text = text
            all[i].removeAt = nil
            return
        }
        if let last = all.last, now.timeIntervalSince(last.shownAt) < Self.keepWindow {
            for i in all.indices where all[i].pushedAt == nil { all[i].pushedAt = now }
            let olds = all.filter { $0.pushedAt != nil }
            if olds.count > Self.maxOld { all.removeFirst(olds.count - Self.maxOld) }
        } else {
            all.removeAll()
        }
        all.append(Line(id: id, text: text, source: source, shownAt: now))
    }

    mutating func clear(id: Int?, now: Date = Date()) {
        for i in all.indices where id == nil || all[i].id == id {
            let due = all[i].shownAt.addingTimeInterval(Self.readingTime(all[i].text))
            all[i].removeAt = max(now, due)
        }
        tick(now: now)
    }

    mutating func removeAll() { all.removeAll() }

    /// Süresi dolanları kaldırır, solanları işaretler.
    mutating func tick(now: Date = Date()) {
        all.removeAll { line in
            if let r = line.removeAt, r <= now { return true }
            if let p = line.pushedAt, now.timeIntervalSince(p) >= Self.keepWindow + Self.fadeDuration { return true }
            return false
        }
        for i in all.indices {
            if let p = all[i].pushedAt { all[i].fading = now.timeIntervalSince(p) >= Self.keepWindow }
        }
    }

    /// Bir sonraki değişim anı (zamanlayıcı için).
    func nextChange(after now: Date = Date()) -> Date? {
        var times: [Date] = []
        for line in all {
            if let r = line.removeAt { times.append(r) }
            if let p = line.pushedAt {
                times.append(p.addingTimeInterval(Self.keepWindow))
                times.append(p.addingTimeInterval(Self.keepWindow + Self.fadeDuration))
            }
        }
        return times.filter { $0 > now }.min()
    }

    var lines: [Line] { all }
    var last: Line? { all.last }
}

/// Uzun satırı en çok üç satıra dengeli böler. Konuşan adı ("ARTHUR: …") ilk satırda kalır.
enum BalancedWrap {
    static let limit = 42

    static func wrap(_ text: String) -> String {
        guard !text.contains("\n") else { return text }
        if isSpaceless(text) { return wrapSpaceless(text) }
        guard text.count > limit else { return text }
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return text }
        let lines = min(3, Int((Double(text.count) / Double(limit)).rounded(.up)))
        let target = Double(text.count) / Double(lines)
        var result: [String] = []
        var current = ""
        for word in words {
            let candidate = current.isEmpty ? word : current + " " + word
            if !current.isEmpty, Double(candidate.count) > target, result.count < lines - 1,
               !(result.isEmpty && current.hasSuffix(":") && current.split(separator: " ").count == 1) {
                result.append(current)
                current = word
            } else {
                current = candidate
            }
        }
        if !current.isEmpty { result.append(current) }
        return result.joined(separator: "\n")
    }

    // MARK: Boşluksuz yazı (Japonca)

    /// Japonca gibi sözcük arası boşluk koymayan yazı: kana ya da kanji var.
    static func isSpaceless(_ text: String) -> Bool { TextDirection.hasKana(text) || TextDirection.hasHan(text) }

    /// Satır başına gelmeyecek işaretler (kinsoku).
    private static let noStart: Set<Character> = Set("、。，．・：；？！ー～…‥）」』】〕〉》ゝゞヽヾぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ!?.,:;)]}%⟧")
    /// Satır sonuna gelmeyecek işaretler.
    private static let noEnd: Set<Character> = Set("（「『【〔〈《([{⟦")
    /// Kendisinden sonra bölmenin en doğal olduğu işaretler.
    private static let soft: Set<Character> = Set("、。！？!?,.")

    /// Tam genişlikli karakter iki, yarım genişlikli bir birim sayılır (42 birim ≈ 21 Japonca karakter).
    private static func width(_ c: Character) -> Int {
        guard let s = c.unicodeScalars.first else { return 1 }
        switch s.value {
        case 0x1100...0x115F, 0x2E80...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE30...0xFE4F, 0xFF00...0xFF60,
             0xFFE0...0xFFE6: return 2
        default: return 1
        }
    }

    /// Boşluksuz yazıyı karakter genişliğine göre en çok üç dengeli satıra böler. Latin sözcüğü, `⟦…⟧` işaretini ve
    /// konuşan adını ("KIRK: " / "カーク：") bölmez; satır başına "。" gibi işaret düşmez.
    static func wrapSpaceless(_ text: String) -> String {
        let chars = Array(text)
        var cumulative: [Int] = [0]
        for c in chars { cumulative.append(cumulative.last! + width(c)) }
        let total = cumulative.last!
        guard total > limit, chars.count > 1 else { return text }
        let lines = min(3, Int((Double(total) / Double(limit)).rounded(.up)))
        let target = Double(total) / Double(lines)

        // Konuşan adı ilk satırda adıyla birlikte kalır.
        var earliest = 1
        if let (speaker, _) = Speaker.split(text) { earliest = max(earliest, speaker.count + 3) }

        // Bölünebilen yerler: i, chars[i]'nin yeni satırın ilk karakteri olduğu yer.
        var depth = 0
        var allowed = [Bool](repeating: false, count: chars.count)
        for i in 0..<chars.count {
            if i > 0, chars[i - 1] == "⟦" { depth += 1 }
            if i > 0, chars[i - 1] == "⟧" { depth = max(0, depth - 1) }
            guard i >= earliest, depth == 0 else { continue }
            let prev = chars[i - 1], next = chars[i]
            if noStart.contains(next) || noEnd.contains(prev) { continue }
            // Latin sözcük, sayı ("$1,000,000", "6.5") ve adres ("192.168.1.20") ortasından bölünmez.
            if prev.isASCII, next.isASCII, prev != " " { continue }
            if next == " " { continue }  // boşluk bir önceki satırın sonunda kalır, atılır
            allowed[i] = true
        }

        var breaks: [Int] = []
        for j in 1..<lines {
            let goal = target * Double(j)
            var best: (index: Int, score: Double)?
            for i in ((breaks.last ?? 0) + 1)..<chars.count where allowed[i] {
                var score = abs(Double(cumulative[i]) - goal)
                if soft.contains(chars[i - 1]) || chars[i - 1] == " " { score -= 6 }
                if best == nil || score < best!.score { best = (i, score) }
            }
            guard let best else { break }
            breaks.append(best.index)
        }
        guard !breaks.isEmpty else { return text }
        var result: [String] = []
        var start = 0
        for b in breaks + [chars.count] {
            let line = String(chars[start..<b]).trimmingCharacters(in: .whitespaces)
            if !line.isEmpty { result.append(line) }
            start = b
        }
        return result.joined(separator: "\n")
    }
}
