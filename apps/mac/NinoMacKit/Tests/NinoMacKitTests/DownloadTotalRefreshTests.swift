// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
import NinoCore
@testable import NinoMacKit

/// Toplam indirme sayacı açılışta saklanan sayıda takılı kalıyordu: yenileme hiçbir yerden çağrılmıyordu.
@MainActor
final class DownloadTotalRefreshTests: XCTestCase {
    private final class Sleeps: @unchecked Sendable {
        let lock = NSLock()
        var durations: [Duration] = []
        var allowed: Int
        init(allowed: Int) { self.allowed = allowed }
        func sleep(_ d: Duration) throws {
            try lock.withLock {
                durations.append(d)
                if durations.count > allowed { throw CancellationError() }
            }
        }
    }

    func testKeepFreshRefreshesAtOnceThenEveryTenMinutes() async {
        let sleeps = Sleeps(allowed: 2)
        var refreshes = 0
        await DownloadCounterService.keepFresh(sleep: { try sleeps.sleep($0) }) { refreshes += 1 }
        XCTAssertEqual(refreshes, 3) // hemen + iki kez 10 dakika sonra
        XCTAssertEqual(sleeps.durations, [.seconds(600), .seconds(600), .seconds(600)])
    }

    private func makeEngine(flavor: AppIdentity.Flavor, stored: Int, served: Int) throws -> (AppState, LiveEngine, SheetsFakeNetwork) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nino-downloads-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "nino-downloads-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? fm.removeItem(at: root)
        }
        let store = SettingsStore(defaults: defaults)
        store.save(MacSettings())
        store.downloadTotal = stored
        var env = LiveEngineEnvironment(
            identity: AppIdentity(flavor: flavor, defaultsDomain: suite, keychainService: "test", folderName: "test"),
            folder: DataFolder(support: root.appendingPathComponent("support"), logs: root.appendingPathComponent("logs")),
            settingsStore: store, vault: MemoryVault(), ports: DisplayLinks.Ports(ingress: 0, legacy: 0, tv: 9, randomFallback: false),
            appVersion: "4.5.3", poolBaseURL: nil, packsBaseURL: nil, poolTransport: nil,
            providerTransport: URLSession.shared, deviceProvider: { nil }, textReader: GameReading.CPUTextReader(),
            clock: GameReading.SystemClock(), checksTranslatorReadiness: false)
        let network = SheetsFakeNetwork { request in
            request.url?.path.hasSuffix("v1/config") == true ? SheetsFakeNetwork.json(200, ["downloads": served]) : (404, Data())
        }
        env.network = network
        env.makeSource = { _, _ in SessionSource(frames: ScriptedFrameSource(steps: [], interval: .milliseconds(40))) }
        let state = AppState()
        let engine = LiveEngine(state: state, environment: env)
        return (state, engine, network)
    }

    private func waitFor(_ state: AppState, _ value: Int) async {
        for _ in 0..<200 where state.downloadTotal != value { try? await Task.sleep(for: .milliseconds(10)) }
    }

    func testRefreshReplacesStoredTotal() async throws {
        let (state, engine, network) = try makeEngine(flavor: .testing, stored: 151, served: 8124)
        _ = engine
        XCTAssertEqual(state.downloadTotal, 151) // açılışta saklanan
        XCTAssertTrue(network.requests.isEmpty)  // deneme yapısı ağa kendiliğinden çıkmaz
        state.refreshDownloadTotal()
        await waitFor(state, 8124)
        XCTAssertEqual(state.downloadTotal, 8124)
        XCTAssertEqual(engine.env.settingsStore.downloadTotal, 8124)
    }

    func testReleaseLaunchRefreshes() async throws {
        let (state, engine, network) = try makeEngine(flavor: .release, stored: 151, served: 8124)
        _ = engine
        await waitFor(state, 8124)
        XCTAssertEqual(state.downloadTotal, 8124)
        XCTAssertEqual(network.requests.filter { $0.url?.path.hasSuffix("v1/config") == true }.count, 1)
    }
}
