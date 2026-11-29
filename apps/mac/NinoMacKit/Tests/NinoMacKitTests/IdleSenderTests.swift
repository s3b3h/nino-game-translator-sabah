// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import Network
import NinoCore
import XCTest
@testable import NinoMacKit

/// Boştaki Mac TV'yi tutmaz (protokol.md "Gönderici durumu"): fiş çıkıkken (çeviri kapalı) giden bağlantı ve yeniden
/// bağlanma yok; sunucular açık kalır ve bağlanan TV'ye boşta olduğunu söyler; çeviri başlayınca etkin der.
/// TV: NinoCore'un gerçek TV sunucusu, yalnız 127.0.0.1; portlar sistemin seçtiği.
@MainActor
final class IdleSenderTests: XCTestCase {
    final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [String] = []
        func add(_ s: String) { lock.withLock { items.append(s) } }
        var all: [String] { lock.withLock { items } }
    }

    private func makeEngine(tvPort: UInt16) throws -> (LiveEngine, AppState, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nino-idle-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "nino-idle-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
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
        SettingsStore(defaults: defaults).save(settings)
        var env = LiveEngineEnvironment(
            identity: AppIdentity(flavor: .testing, defaultsDomain: suite, keychainService: "test", folderName: "test"),
            folder: DataFolder(support: root, logs: root), settingsStore: SettingsStore(defaults: defaults), vault: vault,
            ports: DisplayLinks.Ports(ingress: 0, legacy: 0, tv: tvPort, randomFallback: false),
            appVersion: "4.5.0", poolBaseURL: nil, packsBaseURL: nil, poolTransport: nil,
            providerTransport: URLSession.shared, deviceProvider: { nil }, textReader: GameReading.VisionTextReader(),
            clock: GameReading.SystemClock(), checksTranslatorReadiness: false)
        env.makeSource = { _, callbacks in
            callbacks.status(.ps5(.streaming))
            return SessionSource(frames: IdleFrameSource())
        }
        env.makeTranslator = { _ in SessionEndToEndTests.DictionaryTranslator(table: [:]) }
        let state = AppState()
        return (LiveEngine(state: state, environment: env), state, root)
    }

    private func outgoingLinks(_ engine: LiveEngine) -> Int { engine.liveTVLinks.values.filter { $0.route == .outgoing }.count }

    private func waitFor(_ what: String, timeout: TimeInterval = 5, _ condition: () async -> Bool) async throws {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(30))
        }
        XCTFail("beklenen olmadı: \(what)")
    }

    /// `/events`'teki `state` olaylarının `active` değerleri.
    private func readStates(port: UInt16, into states: Collected) -> Task<Void, Never> {
        Task {
            let url = URL(string: "http://127.0.0.1:\(port)/events?model=Deneme")!
            guard let (bytes, _) = try? await URLSession.shared.bytes(from: url) else { return }
            var event = ""
            do {
                for try await line in bytes.lines {
                    if line.hasPrefix("event: ") { event = String(line.dropFirst(7)) }
                    if line.hasPrefix("data: "), event == "state" { states.add(String(line.dropFirst(6))) }
                }
            } catch {}
        }
    }

    private func helloActive(port: UInt16) async throws -> Bool? {
        let (data, _) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/hello")!)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["active"] as? Bool
    }

    func testStopReleasesTVKeepsServersAndReportsIdle() async throws {
        let tv = NinoDisplayServer(options: .init(name: "Deneme TV", port: 0, advertise: false))
        let tvPort = try await tv.start()
        defer { tv.stop() }
        let (engine, state, root) = try makeEngine(tvPort: tvPort)
        defer { try? FileManager.default.removeItem(at: root) }

        engine.startTranslation()
        await engine.lastStart?.value
        XCTAssertEqual(state.translation, .on)
        try await waitFor("çeviri açıkken TV'ye giden bağlantı") { self.outgoingLinks(engine) == 1 }
        let hubActive = await engine.links.hub.senderActive
        XCTAssertTrue(hubActive, "çeviri açık, altyazı TV'de: etkin")
        let legacyPort = try XCTUnwrap(engine.links.legacyPort)
        let active = try await helloActive(port: legacyPort)
        XCTAssertEqual(active, true)
        let states = Collected()
        let reader = readStates(port: legacyPort, into: states)
        defer { reader.cancel() }
        try await waitFor("bağlanınca etkin bildirimi") { states.all == [#"{"active":true}"#] }

        engine.stopTranslation()
        await engine.lastStop?.value
        XCTAssertEqual(state.translation, .off)
        XCTAssertEqual(engine.links.outgoingCount, 0, "fiş çıkık: giden bağlantı yok")
        try await waitFor("TV'ye giden bağlantı kapandı") { self.outgoingLinks(engine) == 0 }
        try await waitFor("durunca boşta bildirimi") {
            // Deneme TV'si de 127.0.0.1'de: giden bağlantı kopunca susturma kalkar ve durum bir kez daha yollanır.
            states.all.first == #"{"active":true}"# && states.all.last == #"{"active":false}"#
        }
        let idle = try await helloActive(port: legacyPort)
        XCTAssertEqual(idle, false, "/hello açık, boşta der")
        XCTAssertTrue(engine.links.isRunning, "8787/47800 dinlemeye devam eder (TV kurulumu)")
        // Yeniden bağlanma da yok (bekçi 5 sn'de bir dener; 6 sn bekle).
        try await Task.sleep(for: .seconds(6))
        XCTAssertEqual(outgoingLinks(engine), 0, "boştaki Mac TV'ye yeniden bağlanmaz")

        // Uyanma: boştayken TV'ye bağlanılmaz.
        engine.reconnectAfterWake()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(engine.links.outgoingCount, 0)
        XCTAssertEqual(outgoingLinks(engine), 0)
        await engine.links.stop()
    }

    func testStopWhileStartingLeavesNoOutgoingLink() async throws {
        let tv = NinoDisplayServer(options: .init(name: "Deneme TV", port: 0, advertise: false))
        let tvPort = try await tv.start()
        defer { tv.stop() }
        let (engine, state, root) = try makeEngine(tvPort: tvPort)
        defer { try? FileManager.default.removeItem(at: root) }
        for _ in 0..<5 {
            engine.startTranslation()
            await Task.yield()
            engine.stopTranslation()
            await engine.lastStart?.value
            await engine.lastStop?.value
        }
        XCTAssertEqual(state.translation, .off)
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertEqual(engine.links.outgoingCount, 0)
        XCTAssertEqual(outgoingLinks(engine), 0, "başlarken durdurulan çeviri TV bağlantısı bırakmaz")
        let hubActive = await engine.links.hub.senderActive
        XCTAssertFalse(hubActive)
        await engine.links.stop()
    }

    /// Bağlanma sürerken TV'lerden kopulursa (çeviri durdu) bağlantı tutulmaz: hub'a eklenmez, bekçisi kurulmaz.
    func testDisconnectDuringPendingConnectLeavesNoOrphan() async throws {
        // Bağlantıyı kabul edip hiç cevap vermeyen "TV": el sıkışma zaman aşımına kadar sürer.
        let accepted = Collected()
        let listener = try NWListener(using: .tcp, on: .any)
        var held: [NWConnection] = []
        listener.newConnectionHandler = { c in
            held.append(c)
            accepted.add("c")
            c.start(queue: .main)
        }
        let ready = Collected()
        listener.stateUpdateHandler = { if case .ready = $0 { ready.add("r") } }
        listener.start(queue: .main)
        defer { listener.cancel(); held.forEach { $0.cancel() } }
        try await waitFor("dinleyici hazır") { !ready.all.isEmpty }
        let port = try XCTUnwrap(listener.port?.rawValue)

        let links = DisplayLinks(ports: DisplayLinks.Ports(ingress: 0, legacy: 0, tv: port, randomFallback: false),
                                 appVersion: "4.5.0")
        let connecting = Task { await links.connect(tvHost: "127.0.0.1") }
        try await waitFor("TV'ye bağlanılıyor") { !accepted.all.isEmpty }
        await links.disconnectTVs()
        await connecting.value
        let keys = await links.hub.keys
        XCTAssertFalse(keys.contains("tv:127.0.0.1"), "yetim bağlantı hub'da kalmaz")
        XCTAssertEqual(links.outgoingCount, 0)
        let before = accepted.all.count
        try await Task.sleep(for: .seconds(NinoLink.pingInterval + 2))
        XCTAssertEqual(accepted.all.count, before, "kopulan TV'ye yeniden bağlanılmaz")
        await links.stop()
    }

    /// Aynı TV'ye aynı anda tek yol: giden bağlantı (47800) açıkken aynı adresin 8787 akışına altyazı gitmez;
    /// giden bağlantı kopunca 8787 yine altyazı alır. Yerel kopya (127.0.0.1 girişi) TV sayılmaz.
    func testOutgoingLinkMutesSameHostLegacyStream() async throws {
        let tv = NinoDisplayServer(options: .init(name: "Deneme TV", port: 0, advertise: false))
        let tvPort = try await tv.start()
        let links = DisplayLinks(ports: DisplayLinks.Ports(ingress: 0, legacy: 0, tv: tvPort, randomFallback: false),
                                 appVersion: "4.5.0")
        await links.start(tvHosts: ["127.0.0.1"])
        let legacy = try XCTUnwrap(links.legacy)
        try await waitFor("giden bağlantı açıldı, 8787 susturuldu") { legacy.mutedHosts == ["127.0.0.1"] }

        let subtitles = Collected()
        let reader = Task {
            let url = URL(string: "http://127.0.0.1:\(links.legacyPort ?? 0)/events?model=Eski")!
            guard let (bytes, _) = try? await URLSession.shared.bytes(from: url) else { return }
            var event = ""
            do {
                for try await line in bytes.lines {
                    if line.hasPrefix("event: ") { event = String(line.dropFirst(7)) }
                    if line.hasPrefix("data: "), event == "subtitle" { subtitles.add(String(line.dropFirst(6))) }
                }
            } catch {}
        }
        defer { reader.cancel() }
        try await waitFor("eski akış bağlandı") { legacy.connectedTVs.count == 1 }
        let p = ShowPayload(id: 1, text: "Tek yol")
        try await links.hub.show(p)
        try await waitFor("yeni yoldan gitti") { tv.current == p }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(subtitles.all.isEmpty, "aynı TV'nin eski akışına gitmez: \(subtitles.all)")

        tv.stop()
        try await waitFor("giden bağlantı koptu, susturma kalktı", timeout: 10) { legacy.mutedHosts.isEmpty }
        try await links.hub.show(ShowPayload(id: 2, text: "Eski yoldan"))
        try await waitFor("eski akış yine alır") { subtitles.all.contains { $0.contains("Eski yoldan") } }
        XCTAssertTrue(DisplayLinks.isLoopback("127.0.0.1"))
        XCTAssertTrue(DisplayLinks.isLoopback("::1"))
        XCTAssertFalse(DisplayLinks.isLoopback("192.168.0.110"))
        await links.stop()
    }
}
