// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import NinoCore

/// Son altyazılar: bir ekran öğesinin (köşe, görev şeridi, ipucu, mesaj kartı) okuduğu yazı aslında altyazı satırı mı?
/// Öğe okuyucuları altyazıyı kendi öğesi sanınca aynı cümle TV'de iki kez çıkıyordu (biri altyazı, biri kutuda).
struct SubtitleEcho {
    /// Bu kadar süre önceki altyazılar da sayılır (öğe okuması altyazıdan geride kalabilir).
    var windowMs = 8_000
    private var recent: [(key: String, words: Set<String>, at: Int)] = []

    mutating func note(_ text: String, at now: Int) {
        let key = TextSimilarity.key(text)
        guard !key.isEmpty else { return }
        recent.removeAll { $0.key == key || now - $0.at > windowMs }
        recent.append((key, Self.words(text), now))
        if recent.count > 6 { recent.removeFirst(recent.count - 6) }
    }

    /// Kaynak yazı son altyazılardan birinin aynısı, parçası ya da (sözcüklerinin çoğuyla) okunuşu mu?
    func echoes(_ source: String, now: Int) -> Bool {
        let key = TextSimilarity.key(source)
        guard key.count >= 6 else { return false }
        let words = Self.words(source)
        for s in recent where now - s.at <= windowMs {
            if s.key.contains(key) || (s.key.count >= 6 && key.contains(s.key)) { return true }
            if words.count >= 3, Double(words.intersection(s.words).count) >= 0.7 * Double(words.count) { return true }
        }
        return false
    }

    static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 2 })
    }
}
