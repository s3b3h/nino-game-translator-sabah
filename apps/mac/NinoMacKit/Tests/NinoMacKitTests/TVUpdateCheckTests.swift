// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import XCTest
@testable import NinoMacKit

/// "Güncellemeleri Denetle"nin TV tarafı: yalnız okuyan denetim, karar kuralları, "Yeni Sürümü Kur" eylemi.
@MainActor
final class TVUpdateCheckTests: XCTestCase {
    func testDecideRules() {
        typealias S = TVUpdateStatus
        XCTAssertEqual(S.decide(paired: false, bundled: "0.7.0", connected: [], known: nil, legacyCard: nil, tvOn: true),
                       .none, "eşli TV yoksa satır yok")
        XCTAssertEqual(S.decide(paired: true, bundled: nil, connected: [], known: nil, legacyCard: nil, tvOn: true), .none)
        XCTAssertEqual(S.decide(paired: true, bundled: "0.7.0", connected: ["0.7.0"], known: nil, legacyCard: nil,
                                tvOn: false), .upToDate(version: "0.7.0"), "bağlı TV uygulamasının sürümü esas")
        XCTAssertEqual(S.decide(paired: true, bundled: "0.7.0", connected: ["0.6.2", nil], known: "0.7.0",
                                legacyCard: nil, tvOn: true),
                       .outdated(installed: "0.6.2", bundled: "0.7.0", legacy: false))
        XCTAssertEqual(S.decide(paired: true, bundled: "0.7.0", connected: [nil], known: nil, legacyCard: nil, tvOn: true),
                       .outdated(installed: "", bundled: "0.7.0", legacy: false), "sürüm bildirmeyen eski uygulama")
        XCTAssertEqual(S.decide(paired: true, bundled: "0.7.0", connected: [], known: "0.7.0", legacyCard: nil,
                                tvOn: false), .unreachable, "TV kapalı")
        XCTAssertEqual(S.decide(paired: true, bundled: "0.7.0", connected: [], known: nil, legacyCard: nil, tvOn: true),
                       .appClosed)
        XCTAssertEqual(S.decide(paired: true, bundled: "0.7.0", connected: [], known: "0.5.0", legacyCard: nil,
                                tvOn: true), .outdated(installed: "0.5.0", bundled: "0.7.0", legacy: false))
        XCTAssertEqual(S.decide(paired: true, bundled: "0.7.0", connected: [], known: nil, legacyCard: "3.4",
                                tvOn: false), .outdated(installed: "3.4", bundled: "0.7.0", legacy: true))
    }

    func testInstallingResolvesFromCard() {
        XCTAssertEqual(TVUpdateStatus.installing.resolved(card: .working), .installing)
        XCTAssertEqual(TVUpdateStatus.installing.resolved(card: .ready(version: "0.7.0", lgHoursLeft: nil)),
                       .upToDate(version: "0.7.0"))
        XCTAssertEqual(TVUpdateStatus.unreachable.resolved(card: .ready(version: "0.7.0", lgHoursLeft: nil)),
                       .unreachable)
        XCTAssertEqual(UpdateCenter.tvNeedsUpdate(.outdated(installed: "1", bundled: "2", legacy: false)), true)
        XCTAssertEqual(UpdateCenter.upToDateKey(.upToDate(version: "1")), "home.update.allUpToDate")
        XCTAssertEqual(UpdateCenter.upToDateKey(.unreachable), "home.update.tvOff")
        XCTAssertEqual(UpdateCenter.upToDateKey(.none), "home.update.upToDate")
    }

    /// Denetim hiçbir şey kurmaz: TV açık, uygulama bağlı değil, kayıtlı sürüm eski → yalnız "eski" der.
    func testControllerCheckOnlyReads() async throws {
        let f = TVFakes()
        defer { f.cleanUp() }
        let state = AppState(settings: MacSettings())
        let c = TVSetupController(state: state, environment: f.environment())
        let status0 = await c.tvUpdateStatus()
        XCTAssertEqual(status0, .none, "eşli TV yok")

        try f.records.setTV(TVRecord(name: "TCL", host: "192.168.0.110", brand: .androidTV))
        let off = await c.tvUpdateStatus()
        XCTAssertEqual(off, .unreachable)

        f.ports.set("192.168.0.110", 5555, true)
        try f.records.setTVAppVersion("0.6.0")
        let old = await c.tvUpdateStatus()
        XCTAssertEqual(old, .outdated(installed: "0.6.0", bundled: "0.7.0", legacy: false))
        XCTAssertTrue(f.processes.allCalls.isEmpty, "denetim yardımcıyı çalıştırmaz")

        f.server.connected = ["0.7.0"]
        let fresh = await c.tvUpdateStatus()
        XCTAssertEqual(fresh, .upToDate(version: "0.7.0"))
    }

    func testInstallButtonUsesExistingFlow() {
        let state = PreviewEngine.sampleState()
        let engine = PreviewEngine(state: state)
        state.tvUpdate = .outdated(installed: "0.6.0", bundled: "0.7.0", legacy: false)
        state.installTVUpdate()
        XCTAssertEqual(engine.calls.last, "installTVApp")
        XCTAssertEqual(state.tvUpdateShown, .upToDate(version: "4.1.0"), "kurulum bitince güncel")
    }
}
