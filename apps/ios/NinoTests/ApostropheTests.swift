// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import XCTest
@testable import Nino

/// Kesme işaretleri (' ve ’) iPhone → TV yolunun hiçbir adımında silinmemeli.
final class ApostropheTests: XCTestCase {
    private let straight = "Skunk ape'i takip ediyorum."
    private let curly = "BuckMe’yi aç, Lucia’nın yanına git."

    private func decodedText(_ data: Data, path: [String]) -> String? {
        var node: Any? = try? JSONSerialization.jsonObject(with: data)
        for key in path {
            if let i = Int(key) { node = (node as? [Any]).flatMap { $0.indices.contains(i) ? $0[i] : nil } }
            else { node = (node as? [String: Any])?[key] }
        }
        return node as? String
    }

    func testSpeakerSplitKeepsApostrophes() {
        let r = ReadingSession.splitSpeaker("KIRK: \(straight)", source: "KIRK: I'm tracking the skunk ape.", showSpeakerNames: true)
        XCTAssertEqual(r.text, straight)
        XCTAssertEqual(ReadingSession.splitSpeaker(curly, source: "Open BuckMe.", showSpeakerNames: true).text, curly)
    }

    func testIconPlaceholdersKeepApostrophes() {
        XCTAssertEqual(IconPlaceholders.ensure(straight, ids: [], language: "tr"), straight)
        XCTAssertEqual(IconPlaceholders.ensure(curly, ids: [], language: "tr"), curly)
        XCTAssertEqual(IconPlaceholders.readable(curly, icons: nil), curly)
        XCTAssertEqual(IconPlaceholders.readable(straight, icons: nil), straight)
    }

    func testShowMessageKeepsApostrophes() throws {
        let msg = NinoMessage.show(ShowPayload(id: 1, text: curly, source: "Open BuckMe's app.", speaker: "Lucia’s mom"))
        let data = msg.encoded()
        XCTAssertEqual(decodedText(data, path: ["text"]), curly)
        XCTAssertEqual(decodedText(data, path: ["source"]), "Open BuckMe's app.")
        XCTAssertEqual(decodedText(data, path: ["speaker"]), "Lucia’s mom")
        guard case let .show(back) = try NinoMessage(data: data) else { return XCTFail("show beklenir") }
        XCTAssertEqual(back.text, curly)
        XCTAssertEqual(back.speaker, "Lucia’s mom")
    }

    func testScreenItemsKeepApostrophes() {
        let e = GameReading.ScreenElement(kind: .map, id: "kart", box: GameReading.Box(left: 0.1, top: 0.1, right: 0.4, bottom: 0.3),
                                          text: "\(straight)\n\(curly)", style: GameReading.ScreenElement.Style(lineHeight: 0.03))
        let payload = ScreenChannel.payload([e])
        XCTAssertEqual(payload.items.first?.text, "\(straight)\n\(curly)")
        let data = NinoEvent.screen(payload).encoded()
        XCTAssertEqual(decodedText(data, path: ["items", "0", "text"]), "\(straight)\n\(curly)")
    }

    func testPhoneCardsKeepApostrophes() {
        let e = GameReading.ScreenElement(kind: .map, id: "kart", box: GameReading.Box(left: 0.1, top: 0.1, right: 0.4, bottom: 0.3),
                                          text: curly, style: GameReading.ScreenElement.Style(lineHeight: 0.03))
        let boxes = MobileCards.build([e], order: []).boxes
        let all = boxes.map { card -> String in
            switch card {
            case let .map(title, body, _): return ([title] + body).joined(separator: " ")
            case let .line(_, text, _): return text
            case let .phone(title, bubbles): return ([title ?? ""] + bubbles.map(\.text)).joined(separator: " ")
            }
        }.joined(separator: " ")
        XCTAssertTrue(all.contains("BuckMe’yi") && all.contains("Lucia’nın"), all)
    }
}
