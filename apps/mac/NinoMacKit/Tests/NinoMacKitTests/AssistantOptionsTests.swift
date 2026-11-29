// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import XCTest
@testable import NinoMacKit

/// Nino'ya Sor: teşhis sorusunun `options` düğmeleri.
@MainActor
final class AssistantOptionsTests: XCTestCase {
    static let question = "Nino'yu hangi TV'de kullanıyorsunuz?\n\n1. Samsung TV\n2. LG TV\n3. Android TV / Google TV"
    static let labels = ["Samsung TV", "LG TV", "Android TV / Google TV"]

    private func map(_ body: [String: Any]) -> Result<AssistantReply, AssistantError> {
        AssistantContract.interpret(status: 200, data: try! JSONSerialization.data(withJSONObject: body))
    }

    func testReplyDecodesOptionsWhenPresent() {
        XCTAssertEqual(map(["ok": true, "reply": Self.question, "options": Self.labels]),
                       .success(AssistantReply(text: Self.question, reportID: nil, options: Self.labels)))
        // Boş ve yazı olmayan ögeler atlanır; etiketin kendisine dokunulmaz.
        XCTAssertEqual(try map(["ok": true, "reply": "x", "options": ["A ", "", "  ", 3, "B"]]).get().options,
                       ["A ", "B"])
    }

    func testReplyWithoutOptionsStaysEmpty() {
        XCTAssertEqual(try map(["ok": true, "reply": "Merhaba"]).get().options, [])
        XCTAssertEqual(try map(["ok": true, "reply": "Merhaba", "options": "Samsung TV"]).get().options, [])
        XCTAssertEqual(try map(["ok": true, "reply": "Merhaba", "options": NSNull()]).get().options, [])
    }

    func testOptionButtonSendsLabelAndKeepsReplyVerbatim() async throws {
        let chat = AssistantChat()
        var sent: [[AssistantMessage]] = []
        var answers: [AssistantReply] = [AssistantReply(text: Self.question, reportID: nil, options: Self.labels),
                                        AssistantReply(text: "Samsung'da şöyle yapalım.", reportID: nil)]
        let ask: @MainActor ([AssistantMessage]) async -> Result<AssistantReply, AssistantError> = { chat in
            sent.append(chat)
            return .success(answers.removeFirst())
        }
        chat.send(text: "TV'de altyazı çıkmıyor", using: ask)
        XCTAssertEqual(chat.visibleOptions, [], "beklerken düğme yok")
        await chat.waitForReply()
        XCTAssertEqual(chat.visibleOptions, Self.labels)

        // Yazmaya başlayınca düğmeler kalkar.
        chat.draft = "S"
        XCTAssertEqual(chat.visibleOptions, [])
        chat.draft = ""
        XCTAssertEqual(chat.visibleOptions, Self.labels)

        chat.choose(option: "Samsung TV", using: ask)
        XCTAssertEqual(chat.messages.last?.role, .user)
        XCTAssertEqual(chat.messages.last?.text, "Samsung TV")
        XCTAssertEqual(chat.visibleOptions, [])
        await chat.waitForReply()
        // Yeni cevabın seçeneği yok: eski düğmeler geri gelmez.
        XCTAssertEqual(chat.visibleOptions, [])

        let second = try XCTUnwrap(sent.last)
        XCTAssertEqual(second.map(\.text), ["TV'de altyazı çıkmıyor", Self.question, "Samsung TV"])

        // Sunucuya giden gövdede Nino'nun cevabı birebir, seçenekler ayrı alan olarak gitmez.
        let body = try AssistantContract.body(for: second, context: AssistantContext(install: "i", app: "4.5.0",
                                                                                     language: "tr", device: ""))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 3)
        XCTAssertEqual(messages[1]["role"] as? String, "assistant")
        XCTAssertEqual(messages[1]["text"] as? String, Self.question)
        XCTAssertEqual(messages[2]["text"] as? String, "Samsung TV")
        XCTAssertNil(messages[1]["options"])
    }

    func testOnlyLastNinoMessageOffersOptions() async {
        let chat = AssistantChat()
        chat.send(text: "soru") { _ in .success(AssistantReply(text: Self.question, reportID: nil, options: Self.labels)) }
        await chat.waitForReply()
        chat.send(text: "başka bir şey") { _ in .failure(.offline) }
        await chat.waitForReply()
        XCTAssertEqual(chat.visibleOptions, [], "son mesaj hata balonu")
        chat.choose(option: "LG TV") { _ in .success(AssistantReply(text: "x", reportID: nil)) }
        XCTAssertEqual(chat.messages.last?.text, "", "görünmeyen seçenek gönderilmez")
    }
}
