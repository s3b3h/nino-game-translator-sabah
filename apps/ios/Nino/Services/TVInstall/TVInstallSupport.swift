// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import UIKit

/// Kurulum sırasında ekranda yazan adım.
enum InstallStage: Equatable, Sendable {
    case connecting, reading, installing, uninstalling, launching
    /// Samsung
    case signIn, certificate, signing
    /// Android TV
    case pairing, approveOnTV, waitingForPlay
    /// LG
    case fetchingKey
}

/// Kurulum bitince: TV'deki sürüm ve gerçekten kurulup kurulmadığı (zaten güncelse false).
struct TVInstallOutcome: Equatable, Sendable {
    var version: String
    var installed: Bool
}

/// TV kurulumunun dosyaları: `Application Support/Nino/tv/` (kalicilik.md: tv/adb, tv/sdb, tv/samsung, tv/lg,
/// tv/tvinstall.log). İndirilen TV paketleri `tv/packages/` altında durur.
struct TVInstallFiles: Sendable {
    let root: URL

    init(support: URL) { root = support.appendingPathComponent("tv", isDirectory: true) }
    init(root: URL) { self.root = root }

    func folder(_ name: String) -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    var adb: URL { folder("adb") }
    var sdb: URL { folder("sdb") }
    var samsung: URL { folder("samsung") }
    var lg: URL { folder("lg") }
    var packages: URL { folder("packages") }
    var logFile: URL { root.appendingPathComponent("tvinstall.log") }

    /// LG geliştirici modu anahtarının dosyası (adresteki harf/rakam/`._-` dışı `_`).
    func lgKeyFile(host: String) -> URL {
        let safe = String(host.trimmingCharacters(in: .whitespaces).map { c -> Character in
            c.isASCII && (c.isLetter || c.isNumber || "._-".contains(c)) ? c : "_"
        })
        return lg.appendingPathComponent(safe + ".key")
    }
}

/// Kurulum günlüğü: her adım ve TV'nin yanıtları (`yyyy-MM-dd HH:mm:ss satır`). 512 KB'yi geçince baştan başlar.
final class TVInstallLog: @unchecked Sendable {
    let file: URL
    private let lock = NSLock()
    private let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    init(file: URL) { self.file = file }

    func write(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        let text = Data("\(stamp.string(from: Date())) \(line)\n".utf8)
        let fm = FileManager.default
        try? fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: file.path))?[.size] as? Int, size > 512 * 1024 {
            try? fm.removeItem(at: file)
        }
        if let handle = try? FileHandle(forWritingTo: file) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: text)
            try? handle.close()
        } else {
            try? text.write(to: file)
        }
    }

    /// Çok satırlı TV yanıtlarını kısaltır.
    static func short(_ text: String, limit: Int = 600) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count <= limit ? t : String(t.prefix(limit)) + "…"
    }
}

/// Bloklayan kurulum kodunu arka planda çalıştırır; adımlar ana iş parçacığına iletilir.
@MainActor
func runOffMain<T: Sendable>(_ work: @escaping @Sendable (@escaping @Sendable (InstallStage) -> Void) throws -> T,
                             stage: @escaping @MainActor (InstallStage) -> Void) async throws -> T {
    // Kurulum sürerken kullanıcı başka uygulamaya geçebilir (TV'deki kodu okumak, parolayı kopyalamak). iOS'tan ek süre
    // istenir; yoksa uygulama askıya alınıp kurulum yarıda, günlüğe hiçbir şey yazılmadan kalıyordu (LG bildirimleri).
    let grace = UIApplication.shared.beginBackgroundTask(withName: "nino.tvinstall")
    defer { if grace != .invalid { UIApplication.shared.endBackgroundTask(grace) } }
    return try await Task.detached(priority: .userInitiated) {
        try work { s in Task { @MainActor in stage(s) } }
    }.value
}

/// TV paketinin aktarım ilerlemesi (indirme ve TV'ye gönderim); kurulum ekranı yüzde ve MB olarak gösterir.
final class TVTransfer: @unchecked Sendable {
    enum Kind: Equatable, Sendable { case download, upload }
    struct State: Equatable, Sendable {
        var kind: Kind
        var done: Int64
        var total: Int64
        var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
    }

    static let shared = TVTransfer()
    private let lock = NSLock()
    private var state: State?

    var current: State? { lock.withLock { state } }

    func report(_ kind: Kind, done: Int64, total: Int64) {
        guard total > 0 else { return }
        lock.withLock { state = State(kind: kind, done: max(0, min(done, total)), total: total) }
    }

    func clear() { lock.withLock { state = nil } }
}

/// Bloklayan HTTP isteği (kurulum iş parçacığından). 2xx değilse ya da yanıt yoksa hata.
enum BlockingHTTP {
    struct Failure: Error, CustomStringConvertible {
        let status: Int
        let body: Data
        let reason: String
        var description: String { status == 0 ? reason : "HTTP \(status): \(String(decoding: body.prefix(300), as: UTF8.self))" }
    }

    static func send(_ request: URLRequest, session: URLSession = .shared,
                     progress: ((_ received: Int64, _ total: Int64) -> Void)? = nil) throws -> Data {
        let done = DispatchSemaphore(value: 0)
        let box = LockedValue<(Data?, URLResponse?, Error?)>((nil, nil, nil))
        let task = session.dataTask(with: request) { data, response, error in
            box.set((data, response, error))
            done.signal()
        }
        task.resume()
        let deadline = DispatchTime.now() + request.timeoutInterval + 5
        // İlerleme isteniyorsa beklerken dörtte bir saniyede bir okunur.
        while true {
            let step = min(deadline, DispatchTime.now() + (progress == nil ? request.timeoutInterval + 5 : 0.25))
            if done.wait(timeout: step) == .success { break }
            if DispatchTime.now() >= deadline {
                task.cancel()
                throw Failure(status: 0, body: Data(), reason: "no answer")
            }
            progress?(task.countOfBytesReceived, task.countOfBytesExpectedToReceive)
        }
        let (data, response, error) = box.get()
        if let error { throw Failure(status: 0, body: Data(), reason: error.localizedDescription) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else { throw Failure(status: status, body: data ?? Data(), reason: "") }
        return data ?? Data()
    }

    static func get(_ url: URL, timeout: TimeInterval, progress: ((Int64, Int64) -> Void)? = nil) throws -> Data {
        var r = URLRequest(url: url)
        r.timeoutInterval = timeout
        return try send(r, progress: progress)
    }
}
