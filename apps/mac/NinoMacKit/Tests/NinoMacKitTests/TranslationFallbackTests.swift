// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import NinoCore
import XCTest
@testable import NinoMacKit

/// Anahtar yokken paketsiz oyunda çeviri durmaz: cihaz içi çeviri, o da yoksa havuzun ücretsiz çevirisi.
/// Ayrıca anahtar önerisi, dil paketi önerisi ve Sistem sağlığı "Çeviri" satırının kuralları.
final class TranslationFallbackTests: XCTestCase {
    private let line = "We need to get out of the city before the storm hits."

    // MARK: Zincir

    func testNoKeyNoDeviceUsesPoolTranslation() async throws {
        let server = FakePoolServer(answer: "Fırtına vurmadan şehirden çıkmalıyız.")
        let built = await build(pool: server, device: nil)
        XCTAssertNil(built.onlineEngine)
        XCTAssertEqual(built.providerNames, ["pool"])
        let out = await built.translator.translate(line)
        XCTAssertEqual(out.text, "Fırtına vurmadan şehirden çıkmalıyız.")
        XCTAssertFalse(out.failed)
    }

    func testNoKeyDeviceFirstThenPoolWhenDeviceFails() async throws {
        let server = FakePoolServer(answer: "Havuzdan gelen çeviri.")
        let device = FakeDevice(result: .success("Cihazın çevirisi."))
        let built = await build(pool: server, device: device)
        XCTAssertEqual(built.providerNames, ["device", "pool"])
        let out = await built.translator.translate(line)
        XCTAssertEqual(out.text, "Cihazın çevirisi.")

        // Dil paketi eksik: cihaz içi çeviri hata verir, havuz devralır.
        let broken = await build(pool: FakePoolServer(answer: "Havuzdan gelen çeviri."),
                                 device: FakeDevice(result: .failure(TranslationProviderError.badResponse)))
        let out2 = await broken.translator.translate(line)
        XCTAssertEqual(out2.text, "Havuzdan gelen çeviri.")
        XCTAssertFalse(out2.failed)
    }

    func testPoolSilentDoesNotRestOrFail() async throws {
        // Sunucu cevap vermez (null): boş sonuç sıradakine geçer, halka dinlenmeye alınmaz.
        let server = FakePoolServer(answer: nil)
        let built = await build(pool: server, device: nil)
        for _ in 0..<4 {
            let out = await built.translator.translate(line)
            XCTAssertTrue(out.failed)
        }
        let p = PoolFallbackProvider(pool: makePool(server, enabled: true), deadline: .milliseconds(200))
        let text = try await p.translate(line, from: "en", to: "tr")
        XCTAssertEqual(text, "")
    }

    func testPoolSharingOffIsRespected() async throws {
        let server = FakePoolServer(answer: "Gitmemeliydi.")
        let built = await build(pool: server, device: nil, sharePool: false)
        let out = await built.translator.translate(line)
        XCTAssertTrue(out.failed)
        XCTAssertEqual(server.translateCalls, 0)
    }

    func testPlaceholderTextNeverGoesToPool() async throws {
        let server = FakePoolServer(answer: "x")
        let p = PoolFallbackProvider(pool: makePool(server, enabled: true), deadline: .milliseconds(200))
        let text = try await p.translate("Talk to ⟦0⟧ now, please.", from: "en", to: "tr")
        XCTAssertEqual(text, "")
        XCTAssertEqual(server.translateCalls, 0)
    }

    // MARK: Öneriler ve Sistem sağlığı

    func testTranslationPathRules() {
        typealias R = TranslationNudgeRules
        XCTAssertEqual(R.path(engine: .gemini, readiness: .languagePackMissing(source: "en", target: "tr"),
                              sharePool: true, sourceLanguage: "en"), .engine(.gemini))
        XCTAssertEqual(R.path(engine: nil, readiness: .ready, sharePool: true, sourceLanguage: "en"), .poolAndDevice)
        XCTAssertEqual(R.path(engine: nil, readiness: .ready, sharePool: false, sourceLanguage: "en"), .deviceOnly)
        let missing = R.path(engine: nil, readiness: .languagePackMissing(source: "en", target: "tr"),
                             sharePool: true, sourceLanguage: "en")
        XCTAssertEqual(missing, .poolOnly(packMissing: true))
        XCTAssertEqual(missing.level, .fair)
        XCTAssertEqual(R.path(engine: nil, readiness: .languagePackMissing(source: "en", target: "tr"),
                              sharePool: false, sourceLanguage: "en").level, .problem)
        XCTAssertEqual(R.path(engine: nil, readiness: .ready, sharePool: true, sourceLanguage: "en").level, .good)
    }

    @MainActor
    func testHealthTranslatorRowShowsPath() {
        let state = AppState()
        state.translator = .languagePackMissing(source: "en", target: "tr")
        let row = HealthChecks.translatorRow(state, locale: Locale(identifier: "tr"))
        XCTAssertEqual(row.value, "Dil paketi eksik: yalnız Nino havuzu")
        XCTAssertEqual(row.level, .fair)
        XCTAssertNotNil(row.advice)
        state.translator = .ready
        XCTAssertEqual(HealthChecks.translatorRow(state, locale: Locale(identifier: "tr")).value,
                       "Anahtar yok: Nino havuzu + bu Mac'in çevirisi")
        state.settings.onlineTranslation = true
        state.settings.onlineEngine = .gemini
        state.settingsStatus.savedKeys = [.gemini]
        let ready = HealthChecks.translatorRow(state, locale: Locale(identifier: "tr"))
        XCTAssertEqual(ready.level, .good)
        XCTAssertTrue(ready.value.contains("Gemini"))
    }

    @MainActor
    func testKeySuggestionRules() throws {
        let suite = "nino-nudge-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = AppState()
        state.nudges.attach(defaults: defaults)
        state.setupStep = .done
        state.game = RecognizedGame(id: "hollow-knight-silksong", name: "Hollow Knight Silksong", poolFirst: false,
                                    evidence: .screen)
        XCTAssertEqual(state.keySuggestionGame?.id, "hollow-knight-silksong")

        // Paketli, havuz öncelikli, tahmini oyun ya da anahtar varken yok.
        state.settingsStatus.gamePacks = [GamePackInfo(id: "x", name: "Hollow Knight Silksong", lines: 10)]
        XCTAssertNil(state.keySuggestionGame)
        state.settingsStatus.gamePacks = []
        state.game?.poolFirst = true
        XCTAssertNil(state.keySuggestionGame)
        state.game?.poolFirst = false
        state.game?.evidence = .lastPlayed
        XCTAssertNil(state.keySuggestionGame)
        state.game?.evidence = .console
        state.settings.onlineTranslation = true
        state.settings.onlineEngine = .deepl
        state.settingsStatus.savedKeys = [.deepl]
        XCTAssertNil(state.keySuggestionGame)
        state.settings.onlineTranslation = false
        XCTAssertNotNil(state.keySuggestionGame)

        // Kapatılınca o oyunda bir daha çıkmaz (kalıcı).
        state.nudges.dismissKeySuggestion(gameID: "hollow-knight-silksong")
        XCTAssertNil(state.keySuggestionGame)
        let again = AppState()
        again.nudges.attach(defaults: defaults)
        XCTAssertTrue(again.nudges.dismissedKeyGames.contains("hollow-knight-silksong"))

        // Dil paketi önerisi bir kez (macOS 26'da Apple'ın indirme penceresi, eski öneriden ayrı sayılır).
        state.translator = .languagePackMissing(source: "en", target: "tr")
        XCTAssertTrue(state.offersLanguagePack)
        if LanguagePackDownload.isAvailable {
            state.nudges.markLanguagePackOffered() // eski öneri gösterilmiş olsa da indirme bir kez istenir
            XCTAssertTrue(state.offersLanguagePack)
            state.nudges.markLanguagePackDownloadAsked()
        } else {
            state.nudges.markLanguagePackOffered()
        }
        XCTAssertFalse(state.offersLanguagePack)
        let third = AppState()
        third.nudges.attach(defaults: defaults)
        third.setupStep = .done
        third.translator = .languagePackMissing(source: "en", target: "tr")
        XCTAssertFalse(third.offersLanguagePack)
    }

    // MARK: Yardımcılar

    private func makePool(_ server: FakePoolServer, enabled: Bool) -> PoolClient {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nino-fallback-\(UUID().uuidString)")
        let config = PoolConfiguration(baseURL: URL(string: "https://pool.invalid")!, enabled: enabled, appVersion: "test")
        return PoolClient(configuration: config, transport: server,
                          translations: PoolTranslations(root: root, language: "tr"), install: "test-install")
    }

    private func build(pool server: FakePoolServer, device: TranslationProvider?,
                       sharePool: Bool = true) async -> TranslatorFactory.Built {
        var settings = MacSettings()
        settings.sharePool = sharePool
        settings.onlineTranslation = true
        settings.onlineEngine = .gemini   // anahtar yok: çevrimiçi motor devrede değil
        let input = TranslatorFactory.Inputs(
            settings: settings, library: LegacyLibrary(), pool: makePool(server, enabled: sharePool), queue: nil,
            cacheDirectory: nil, secrets: MemorySecretStore(), providerTransport: URLSession.shared,
            deviceProvider: device, onAlert: { _, _ in })
        return await TranslatorFactory().build(input)
    }
}

/// `/v1/translate` sorusuna sabit cevap veren sahte havuz sunucusu (ağ yok).
final class FakePoolServer: PoolTransport, @unchecked Sendable {
    let answer: String?
    private let lock = NSLock()
    private var calls = 0
    private var sent: [URLRequest] = []
    var translateCalls: Int { lock.withLock { calls } }
    var requests: [URLRequest] { lock.withLock { sent } }

    init(answer: String?) { self.answer = answer }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        lock.withLock { sent.append(request) }
        let body: [String: Any]
        if url.path.hasSuffix("/v1/translate") {
            lock.withLock { calls += 1 }
            body = ["ok": true, "translations": [["text": answer as Any? ?? NSNull()]]]
        } else {
            body = ["ok": true]
        }
        let data = try JSONSerialization.data(withJSONObject: body)
        return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

private struct FakeDevice: TranslationProvider {
    let result: Result<String, Error>
    var name: String { "device" }
    func translate(_ text: String, from source: String, to target: String) async throws -> String {
        try result.get()
    }
}

/// "Bu oyun kütüphanede yok" uyarısı ve Ayarlar'daki kütüphane kartı aynı kuraldan gelir.
final class LibraryWarningRuleTests: XCTestCase {
    @MainActor
    func testCardListAndWarningAgreeInEverySetting() {
        let packs = [GamePackInfo(id: "rdr2", name: "Red Dead Redemption 2", lines: 100)]
        for target in MacSettings.targetLanguages {
            for packsOn in [true, false] {
                for source in ["en", "ja"] {
                    var s = MacSettings()
                    s.targetLanguage = target
                    s.gamePacks = packsOn
                    s.sourceLanguage = source
                    let listed = TranslationNudgeRules.libraryGameNames(packs: packs, settings: s)
                    XCTAssertEqual(listed.first, "GTA 6", "GTA 6 her zaman listede")
                    let game = RecognizedGame(id: "rdr2", name: "Red Dead Redemption 2", poolFirst: false, evidence: .screen)
                    let ready = TranslationNudgeRules.hasReadyTranslations(game, packs: packs, settings: s)
                    XCTAssertEqual(listed.contains(game.name), ready, "\(target) paket:\(packsOn) \(source)")
                    let warned = TranslationNudgeRules.keySuggestionGame(game: game, setupComplete: true, engine: nil,
                                                                         settings: s, packs: packs, dismissed: [])
                    if listed.contains(game.name) { XCTAssertNil(warned, "kartta görünen oyun uyarı çıkarmaz") }
                }
            }
        }
        // Arapça paketler de sayılır (önceden yalnız Türkçe sayılıyordu); paketsiz dilde paket listelenmez.
        var ar = MacSettings()
        ar.targetLanguage = "ar"
        XCTAssertTrue(TranslationNudgeRules.libraryGameNames(packs: packs, settings: ar).contains("Red Dead Redemption 2"))
        var ja = MacSettings()
        ja.targetLanguage = "ja"
        XCTAssertEqual(TranslationNudgeRules.libraryGameNames(packs: packs, settings: ja), ["GTA 6"])
        let other = RecognizedGame(id: "silksong", name: "Hollow Knight Silksong", poolFirst: false, evidence: .screen)
        XCTAssertEqual(TranslationNudgeRules.keySuggestionGame(game: other, setupComplete: true, engine: nil,
                                                               settings: ja, packs: packs, dismissed: [])?.id, "silksong")
    }

    func testWarningTextsInAllLanguages() {
        let languages = ["tr", "en", "ar", "hi", "id", "th", "vi", "ur", "bn", "ms", "fil", "nl", "ja"]
        XCTAssertEqual(HomeText.string("home.keySuggestion.title", Locale(identifier: "tr")), "Bu oyun kütüphanede yok")
        XCTAssertEqual(HomeText.string("home.keySuggestion.detail %@", Locale(identifier: "tr"), "Silksong"),
                       "Kütüphanedeki oyunlar ücretsiz çevrilir. Silksong için lütfen API anahtarınızı giriniz; "
                           + "ücretsiz Gemini anahtarı yeterlidir.")
        XCTAssertEqual(HomeText.string("home.keySuggestion.title", Locale(identifier: "en")), "This game isn't in the library")
        XCTAssertEqual(SettingsText.string("settings.library.detail", Locale(identifier: "tr")),
                       "Aşağıdaki oyunlar ücretsiz çevrilir. Diğer oyunlar için lütfen API anahtarınızı giriniz.")
        XCTAssertEqual(SettingsText.string("settings.api.message", Locale(identifier: "en")),
                       "Library games are translated for free. For other games, please add your API key.")
        var titles = Set<String>()
        for l in languages {
            let locale = Locale(identifier: l)
            titles.insert(HomeText.string("home.keySuggestion.title", locale))
            let detail = HomeText.string("home.keySuggestion.detail %@", locale, "Silksong")
            XCTAssertTrue(detail.contains("Silksong"), l)
            XCTAssertTrue(detail.contains("Gemini"), l)
            XCTAssertFalse(detail.contains("%@"), l)
            XCTAssertTrue(SettingsText.string("settings.api.message", locale).contains("API"), l)
        }
        XCTAssertEqual(titles.count, languages.count, "her dilin kendi başlığı var")
    }

    /// Uyarıya tıklanınca: Ayarlar › Çeviri, Gemini satırı açık, API anahtarları kartına kaydırılacak.
    @MainActor
    func testWarningOpensAPIKeysWithGemini() {
        let ui = SettingsUIState.apiKeys()
        XCTAssertEqual(ui.section, .translation)
        XCTAssertEqual(ui.openProvider, .gemini)
        XCTAssertEqual(ui.scrollTarget, .apiKeys)
        let plain = SettingsUIState(section: .translation)
        XCTAssertNil(plain.openProvider)
        XCTAssertNil(plain.scrollTarget)
        let state = AppState()
        state.open(.settingsAPIKeys)
        XCTAssertEqual(state.activeSheet, .settingsAPIKeys)
    }
}

/// Apple dil çifti durumu → ana ekran uyarısı: yalnız indirilebilir çift "paket eksik"tir.
final class TranslatorReadinessMappingTests: XCTestCase {
    func testUnsupportedPairIsNotPackMissing() {
        XCTAssertEqual(TranslatorReadinessCheck.readiness(status: .installed, source: "en", target: "ja"), .ready)
        XCTAssertEqual(TranslatorReadinessCheck.readiness(status: .supported, source: "en", target: "ja"),
                       .languagePackMissing(source: "en", target: "ja"))
        XCTAssertEqual(TranslatorReadinessCheck.readiness(status: .unsupported, source: "en", target: "ur"),
                       .unsupported(source: "en", target: "ur", systemHasTranslator: true))
    }
}
