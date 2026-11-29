// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

#if canImport(Vision) && canImport(CoreText)
import CoreGraphics
import Foundation
import NinoCore
import XCTest
@testable import NinoMacKit

/// Uzun süren oturumda bellek (yalnız `NINO_SOAK=saniye` verilince). Yavaş çevirmen (yerel model gibi 3-6 sn).
@MainActor
final class MemorySoakTests: XCTestCase {
    struct SlowTranslator: SubtitleTranslating {
        func translate(_ sentence: String) async -> SessionTranslation {
            try? await Task.sleep(for: .milliseconds(Int.random(in: 3000...6000)))
            return SessionTranslation(text: "TR " + sentence, origin: .engine)
        }
    }

    /// Yerel model sunucusu yerine: 3-6 sn bekler, OpenAI biçiminde Türkçe cevap verir.
    final class SlowLocalServer: ProviderTransport, @unchecked Sendable {
        let lock = NSLock()
        var calls = 0
        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            lock.withLock { calls += 1 }
            try await Task.sleep(for: .milliseconds(Int.random(in: 3000...6000)))
            let body: [String: Any] = ["choices": [["message": ["role": "assistant", "content": "Şimdi kapıyı ve evi al, kardeşim."]]]]
            let data = try JSONSerialization.data(withJSONObject: body)
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
        }
    }

    static func footprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return Int(info.phys_footprint / 1_048_576)
    }

    func testSlowTranslatorSoak() async throws {
        guard let secs = ProcessInfo.processInfo.environment["NINO_SOAK"].flatMap(Int.init) else {
            throw XCTSkip("NINO_SOAK verilmedi")
        }
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nino-soak-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let folder = DataFolder(support: root.appendingPathComponent("support"), logs: root.appendingPathComponent("logs"))
        let suite = "nino-soak-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let vault = MemoryVault()
        let records = SecureRecords(vault: vault)
        try records.setAccountID(Data(repeating: 7, count: 8))
        try records.setConsole(ConsoleRecord(host: "192.168.0.20", name: "PS5-Deneme",
                                             registKey: Data(repeating: 0x31, count: 16), morning: Data(repeating: 2, count: 16)))
        try records.setTV(TVRecord(name: "Deneme TV", host: "127.0.0.1", brand: .androidTV))
        try records.setSetupComplete(true)
        var settings = MacSettings()
        settings.output = .tv
        settings.videoSource = .ps5
        let real = ProcessInfo.processInfo.environment["NINO_SOAK_REAL"] == "1"
        if real {
            settings.onlineTranslation = true
            settings.onlineEngine = .local
        }
        let store = SettingsStore(defaults: defaults)
        store.save(settings)

        let words = ["gate", "home", "money", "street", "car", "house", "brother", "deal", "night", "city"]
        var steps: [ScriptedFrameSource.Step] = []
        let w = Int(ProcessInfo.processInfo.environment["NINO_SOAK_W"] ?? "") ?? 1920
        let h = w * 9 / 16
        // 12 ayrı kare (sınama karelerinin kendisi belleği şişirmesin), sırayla tekrar.
        let distinct = Int(ProcessInfo.processInfo.environment["NINO_SOAK_LINES"] ?? "") ?? 12
        let images = (0..<distinct).map { i in
            SessionEndToEndTests.frame("Line \(i): you take the \(words[i % 10]) and the \(words[(i * 7) % 10]) now.", width: w, height: h)
        }
        let blank = SessionEndToEndTests.frame(nil, width: w, height: h)
        for i in 0..<(secs / 2 + 4) {
            steps.append(.init(images[i % distinct], repeats: Int(ProcessInfo.processInfo.environment["NINO_SOAK_REP"] ?? "") ?? 45))
            if i % 3 == 2 { steps.append(.init(blank, repeats: 10)) }
        }
        let source = ScriptedFrameSource(steps: steps, interval: .milliseconds(66))
        var env = LiveEngineEnvironment(
            identity: AppIdentity(flavor: .testing, defaultsDomain: suite, keychainService: "test", folderName: "test"),
            folder: folder, settingsStore: store, vault: vault,
            ports: DisplayLinks.Ports(ingress: 0, legacy: 0, tv: 9, randomFallback: false),
            appVersion: "4.5.4", poolBaseURL: nil, packsBaseURL: nil, poolTransport: nil,
            providerTransport: real ? SlowLocalServer() : URLSession.shared, deviceProvider: { nil },
            textReader: GameReading.VisionTextReader(), clock: GameReading.SystemClock(),
            checksTranslatorReadiness: false)
        env.makeSource = { _, callbacks in
            callbacks.status(.ps5(.streaming))
            return SessionSource(frames: source)
        }
        let fast = ProcessInfo.processInfo.environment["NINO_SOAK_FAST"] == "1"
        if !real { env.makeTranslator = { _ in fast ? SessionEndToEndTests.DictionaryTranslator(table: [:]) as SubtitleTranslating : SlowTranslator() } }
        let state = AppState()
        let engine = LiveEngine(state: state, environment: env)
        engine.startTranslation()
        await engine.lastStart?.value
        let start = Self.footprintMB()
        var samples: [Int] = []
        let t0 = Date()
        while Date().timeIntervalSince(t0) < Double(secs) {
            try await Task.sleep(for: .seconds(10))
            samples.append(Self.footprintMB())
            print("SOAK \(Int(Date().timeIntervalSince(t0))) sn: \(samples.last!) MB, geçmiş \(state.history.count)")
        }
        engine.stopTranslation()
        await engine.lastStop?.value
        await engine.links.stop()
        engine.subtitleLog.flush()
        let log = (try? String(contentsOf: folder.subtitleLog, encoding: .utf8)) ?? ""
        let rows = log.split(separator: "\n")
        print("SOAK günlük: okundu \(rows.filter { $0.contains(" okundu ") }.count), çeviri \(rows.filter { $0.contains(" çeviri: ") }.count), gösterildi \(rows.filter { $0.contains("gösterildi") }.count)")
        for r in rows.suffix(12) { print("SOAK| \(r)") }
        print("SOAK başlangıç \(start) MB, son \(samples.last ?? 0) MB, en çok \(samples.max() ?? 0) MB")
    }
}
#endif
