// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import XCTest
@testable import NinoMacKit

/// "Uygulama 5 dakikada bir kapanıyor": takılan OCR yardımcısı öldürülürken ona yazılan kare kopmuş boruya düşüyor,
/// SIGPIPE ana süreci sessizce kapatıyordu (çıkış kodu 141, çökme raporu yok). Açılış SIGPIPE'ı yok sayar.
final class BrokenPipeTests: XCTestCase {
    func testLaunchIgnoresBrokenPipe() {
        NinoAppSupport.ignoreBrokenPipes()
        var current = sigaction()
        sigaction(SIGPIPE, nil, &current)
        XCTAssertEqual(unsafeBitCast(current.__sigaction_u.__sa_handler, to: Int.self), unsafeBitCast(SIG_IGN, to: Int.self))
    }

    /// Ölmüş yardımcıya kare yazmak süreci öldürmez (yazma hata verir, yok sayılır).
    func testWritingToDeadHelperDoesNotKillApp() throws {
        NinoAppSupport.ignoreBrokenPipes()
        let exited = expectation(description: "yardımcı bitti")
        let channel = try HelperChannel.launch(executable: URL(fileURLWithPath: "/usr/bin/true"))
        channel.onExit = { exited.fulfill() }
        channel.resume()
        wait(for: [exited], timeout: 10)
        // Boru tamponundan büyük (bir tam kare kadar): yazma kopmuş boruya düşer.
        for _ in 0..<3 { channel.send(Data(repeating: 7, count: 4 << 20)) }
        let drained = expectation(description: "yazmalar bitti")
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { drained.fulfill() }
        wait(for: [drained], timeout: 5)
        channel.terminate()
    }
}
