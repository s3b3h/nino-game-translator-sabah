// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

/// Oturum günlüğü: bağlantı, uygulama öne/arkaya, Remote Play kütüphanesinin iletileri, çeviri hataları. Son 400 satır
/// tutulur ve `Library/Logs/Nino/session.log`a yazılır (bir sonraki açılışta da okunur). Yalnız "Sorun bildir" ile,
/// kullanıcı gönderince sunucuya gider. 4.5.0'daki bildirimlerde yalnız TV kurulum günlüğü vardı; sebep bulunamıyordu.
final class SessionLog: @unchecked Sendable {
    static let shared = SessionLog()
    static let maxLines = 400

    private let lock = NSLock()
    private var lines: [String] = []
    private var file: URL?
    private var dirty = false
    private var lastRepeat: (text: String, at: Date)?
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    /// Açılışta: önceki çalıştırmanın günlüğü okunur.
    func start(folder: URL) {
        let url = folder.appendingPathComponent("session.log")
        let old = (try? String(contentsOf: url, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        lock.withLock {
            file = url
            lines = Array(old.suffix(Self.maxLines)) + lines
            if lines.count > Self.maxLines { lines.removeFirst(lines.count - Self.maxLines) }
        }
        add("--- açılış")
    }

    /// Bir satır. Aynı satır 10 sn içinde tekrar gelirse yazılmaz (ör. her satırda aynı çeviri hatası).
    func add(_ text: String, now: Date = Date()) {
        let line = text.replacingOccurrences(of: "\n", with: " ")
        lock.withLock {
            if let r = lastRepeat, r.text == line, now.timeIntervalSince(r.at) < 10 { return }
            lastRepeat = (line, now)
            lines.append("\(formatter.string(from: now)) \(String(line.prefix(300)))")
            if lines.count > Self.maxLines { lines.removeFirst(lines.count - Self.maxLines) }
            dirty = true
        }
    }

    /// Diske yazar (arka plana geçerken ve bildirim gönderilirken).
    func flush() {
        let (url, text): (URL?, String?) = lock.withLock {
            guard dirty, let file else { return (nil, nil) }
            dirty = false
            return (file, lines.joined(separator: "\n") + "\n")
        }
        guard let url, let text else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? text.data(using: .utf8)?.write(to: url, options: .atomic)
    }

    func snapshot(last n: Int = maxLines) -> [String] { lock.withLock { Array(lines.suffix(n)) } }
}
