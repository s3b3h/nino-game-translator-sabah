// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation
import NinoCore

/// Okuma oturumunun modele bildirdikleri.
enum ReadingEvent: Sendable {
    /// Altyazı okundu (çeviriye gidiyor).
    case read(id: Int, text: String)
    /// Çeviri ekrana (ve TV'ye) gitti.
    case shown(id: Int, text: String, source: String, fromPack: Bool, latencyMs: Int?)
    case cleared(id: Int?)
    /// Bir okumanın süresi; `text`: okuma boş olmayan yazı döndürdü.
    case ocr(ms: Int, text: Bool)
    /// Okuma takıldı, hat sıfırlandı.
    case stuck
}

/// Bir çeviri oturumu: kare → oyun okuma hattı (`GameReading.Reader`) → çeviri sırası → çevirmen → çıkış.
/// Tarif: NinoCore docs/tarif/oyun-okuma.md. Altyazı dışındaki ekran öğeleri `ScreenLayer`'da.
actor ReadingSession {
    struct Options: Sendable {
        var showSpeakerNames = true
        var position: SubtitlePosition = .bottom
        /// Paketteki hazır çeviri (eşzamanlı). `nil`: paket araması kapalı.
        var packLookup: (@Sendable (String) -> String?)?
        var isTargetLanguage: @Sendable (String) -> Bool = GameReading.TranslationQueue.looksTurkish
        /// Hedef dil (tuş yer tutucusu kaybolursa yerini dil kuralıyla bulmak için).
        var language = "tr"
    }

    let reader: GameReading.Reader
    let layer: ScreenLayer?
    private let translator: Translator
    private let output: SubtitleOutput
    private let clock: GameReading.Clock
    private let options: Options
    private let onEvent: @Sendable (ReadingEvent) -> Void

    private var queue: GameReading.TranslationQueue
    private var subtitles: [Int: GameReading.Subtitle] = [:]
    private var results: [Int: Result] = [:]

    /// Bir satırın çevirisi; tuş simgeleri `⟦Tn⟧` yer tutucusuyla metinde, simgeler ayrı (Mac ile aynı).
    struct Result: Sendable {
        var text: String
        var fromPack: Bool
        var icons: [LinkIcon] = []
    }
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var shownID: Int?
    /// Altyazı çevirisi açık (Ayarlar › Çeviri › "Altyazı çevirisi"); kapalıyken yalnız telefon, harita ve görevler.
    private var subtitlesOn = true
    private var light: Double?
    private var lastImage: CGImage?

    init(reader: GameReading.Reader, translator: Translator, output: SubtitleOutput, clock: GameReading.Clock,
         options: Options = Options(), layer: ScreenLayer? = nil, onEvent: @escaping @Sendable (ReadingEvent) -> Void) {
        self.reader = reader
        self.translator = translator
        self.output = output
        self.clock = clock
        self.options = options
        self.layer = layer
        self.onEvent = onEvent
        queue = GameReading.TranslationQueue(isTargetLanguage: options.isTargetLanguage)
    }

    // MARK: Kareler

    /// Akış bitene ya da görev iptal edilene kadar kareleri işler.
    func run(_ source: FrameSource) async {
        for await frame in source.frames() {
            if Task.isCancelled { break }
            await process(frame.image)
        }
    }

    func process(_ image: CGImage) async {
        lastImage = image
        let out = await reader.process(GameReading.ImageFrame(image))
        if let b = out.brightness { light = b }
        if out.stuck {
            onEvent(.stuck)
            await layer?.reset()
        }
        if let ms = out.ocrMs {
            let text = out.events.contains { if case .subtitleStarted = $0 { true } else { false } }
            onEvent(.ocr(ms: ms, text: text))
        }
        for e in out.events { await handle(e) }
        await perform(queue.tick(now: clock.nowMs))
        await layer?.frame(image, events: out.events, skipped: out.skipped)
    }

    /// Kaynak koptu: hat ve sıra sıfırlanır, ekran temizlenir.
    func reset() async {
        _ = await reader.reset()
        _ = queue.reset()
        for (_, t) in tasks { t.cancel() }
        tasks = [:]
        subtitles = [:]
        results = [:]
        shownID = nil
        try? await output.clear(id: nil)
        onEvent(.cleared(id: nil))
        await layer?.reset()
    }

    /// Durdurma: bekleyen çeviriler bırakılır, TV'deki öğeler kalkar.
    func stop() async {
        for (_, t) in tasks { t.cancel() }
        tasks = [:]
        _ = queue.reset()
        _ = await reader.reset()
        await layer?.reset()
    }

    /// Altyazı çevirisini açar/kapatır; kapanınca bekleyen çeviriler bırakılır ve ekrandaki satır kalkar.
    func setSubtitles(_ on: Bool) async {
        guard on != subtitlesOn else { return }
        subtitlesOn = on
        guard !on else { return }
        for (_, t) in tasks { t.cancel() }
        tasks = [:]
        _ = queue.reset()
        subtitles = [:]
        results = [:]
        if let id = shownID {
            shownID = nil
            try? await output.clear(id: id)
            onEvent(.cleared(id: id))
        }
    }

    // MARK: Okuma olayları

    private func handle(_ e: GameReading.Event) async {
        let now = clock.nowMs
        if !subtitlesOn {
            switch e {
            case .subtitleStarted, .subtitleUpdated, .subtitleCorrected, .subtitleRestored, .subtitleEnded: return
            default: break
            }
        }
        switch e {
        case let .subtitleStarted(s), let .subtitleUpdated(s), let .subtitleCorrected(s):
            onEvent(.read(id: s.id, text: s.text))
            subtitles[s.id] = s
            let pack = options.packLookup?(s.text)
            await perform(queue.enqueue(s.request(packTranslation: pack), now: now))
        case let .subtitleRestored(s):
            subtitles[s.id] = s
            queue.lineRestored(id: s.id)
            if let r = results[s.id] { await show(id: s.id, text: r.text, durationMs: 0, replace: false, fromPack: r.fromPack) }
        case let .subtitleEnded(id):
            queue.lineRemoved(id: id, now: now)
            if shownID == id {
                shownID = nil
                try? await output.clear(id: id)
                onEvent(.cleared(id: id))
            }
        default:
            // Ekran öğeleri `ScreenLayer`'da (kare sonunda bütün olaylarla birlikte verilir).
            break
        }
        trim()
    }

    private func perform(_ actions: [GameReading.TranslationQueue.Action]) async {
        for a in actions {
            switch a {
            case let .translate(r):
                guard let sub = subtitles[r.id] else {
                    await perform(queue.finished(id: r.id, translation: nil, now: clock.nowMs))
                    continue
                }
                let translator = self.translator
                let names = options.showSpeakerNames
                let image = lastImage
                let language = options.language
                tasks[r.id] = Task { [weak self] in
                    let result = await Self.translate(sub, with: translator, showSpeakerNames: names, image: image, language: language)
                    guard !Task.isCancelled else { return }
                    await self?.finished(id: r.id, result: result)
                }
            case let .show(id, text, duration, replace, fromPack):
                await show(id: id, text: text, durationMs: duration, replace: replace, fromPack: fromPack || results[id]?.fromPack == true)
            case let .hide(id):
                if shownID == id { shownID = nil }
                try? await output.clear(id: id)
                onEvent(.cleared(id: id))
            case let .cancel(id):
                tasks.removeValue(forKey: id)?.cancel()
            case let .failed(id):
                await reader.translationFailed(id: id)
            case .dropped, .alreadyTarget, .proposeToPool:
                break
            }
        }
    }

    private func finished(id: Int, result: Result?) async {
        tasks[id] = nil
        if let result { results[id] = result }
        await perform(queue.finished(id: id, translation: result?.text, now: clock.nowMs))
    }

    private func show(id: Int, text: String, durationMs: Int, replace: Bool, fromPack: Bool) async {
        let sub = subtitles[id]
        // Buzlu zemin: altyazının arkasının bulanık hâli, yalnız kutusu bilinen satırda.
        let cover: String? = sub?.box.flatMap { box in lastImage.flatMap { GameReading.Frost.background($0, box: box) } }
        // Mac ile aynı: konuşan adı ayrı (`speaker`, TV adı ayrı çizer), tuş simgeleri yalnız metinde yer tutucusu
        // kalanlar (`icons`).
        let split = Self.splitSpeaker(text, source: sub?.text, showSpeakerNames: options.showSpeakerNames)
        let used = Set(IconPlaceholders.ids(in: split.text))
        let icons = (results[id]?.icons ?? []).filter { used.contains($0.id) }
        let payload = ShowPayload(id: id, text: split.text, source: sub?.text, position: options.position, durationMs: durationMs,
                                  box: sub?.box.map { NinoBox(left: $0.left, top: $0.top, right: $0.right, bottom: $0.bottom) },
                                  paragraphs: split.text.contains("\n") ? true : nil, replace: replace ? true : nil,
                                  light: light, cover: cover, speaker: split.speaker, icons: icons.isEmpty ? nil : icons)
        shownID = id
        try? await output.show(payload)
        let latency = sub.map { max(0, clock.nowMs - $0.startedAt) }
        // Telefon ve geçmiş okunur biçimi görür (`[→]`; ad metnin başında).
        onEvent(.shown(id: id, text: IconPlaceholders.readable(text, icons: icons), source: sub?.text ?? "", fromPack: fromPack, latencyMs: latency))
    }

    private func trim() {
        guard subtitles.count > 32 else { return }
        for k in subtitles.keys.sorted().prefix(subtitles.count - 32) {
            subtitles[k] = nil
            results[k] = nil
        }
    }

    // MARK: Parça parça çeviri

    /// Konuşan etiketi ve tireler çevrilmez; cümleler ayrı çevrilir (oyun-okuma.md §10). Hiçbiri çevrilemezse nil.
    static func translate(_ sub: GameReading.Subtitle, with translator: Translator, showSpeakerNames: Bool,
                          image: CGImage? = nil, language: String = "tr") async -> Result? {
        // Satırda tuş simgesi varsa (`Hold [D-pad] to …`) satır yer tutucuyla tek parça çevrilir (Mac ile aynı).
        let prep = sub.speaker == nil ? GameReading.ButtonIcons.prepare(iconLines(sub), image: image)
            : GameReading.ButtonIcons.Prepared(text: sub.text, icons: [])
        if !prep.icons.isEmpty {
            if Task.isCancelled { return nil }
            let t = await translator.translate(prep.text)
            guard !t.failed else { return nil }
            let text = IconPlaceholders.ensure(t.text.trimmingCharacters(in: .whitespaces), ids: prep.ids, language: language)
            return Result(text: text, fromPack: t.origin == .pack, icons: prep.icons)
        }
        var out = ""
        var translated = false
        var allPack = true
        for part in sub.parts {
            if Task.isCancelled { return nil }
            guard part.translate else {
                if !showSpeakerNames, isSpeakerTag(part.text) { continue }
                out += part.text
                continue
            }
            let t = await translator.translate(part.text)
            if t.failed {
                out += part.text
            } else {
                translated = true
                out += t.text
                if t.origin != .pack { allPack = false }
            }
        }
        guard translated else { return nil }
        return Result(text: out.trimmingCharacters(in: .whitespaces), fromPack: allPack)
    }

    /// Gösterilecek çeviriden konuşan adını ayırır (Mac `SubtitleSession.splitSpeaker` ile aynı kural): yalnız kaynakta
    /// tek bir baştaki etiket varsa ve çeviri o etiketle başlıyorsa. Ayar kapalıysa ad hiç gönderilmez.
    static func splitSpeaker(_ text: String, source: String?, showSpeakerNames: Bool) -> (text: String, speaker: String?) {
        let lines = (source ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard showSpeakerNames, let name = lines.first.flatMap({ GameReading.Speaker.split($0)?.name }),
              lines.filter({ GameReading.Speaker.split($0) != nil }).count == 1 else { return (text, nil) }
        for sep in [":", "："] where text.hasPrefix(name + sep) {
            let body = text.dropFirst(name.count + sep.count).trimmingCharacters(in: .whitespaces)
            return body.contains(where: \.isLetter) ? (body, name) : (text, nil)
        }
        return (text, nil)
    }

    /// Altyazının satırları kutularıyla (kutu satır sayısına eşit bölünür; simge araması için).
    static func iconLines(_ sub: GameReading.Subtitle) -> [GameReading.Line] {
        let texts = sub.lines.isEmpty ? [sub.text] : sub.lines
        guard let b = sub.box, !texts.isEmpty else { return texts.map { GameReading.Line($0) } }
        let step = b.height / Double(texts.count)
        return texts.enumerated().map { i, t in
            GameReading.Line(t, box: GameReading.Box(left: b.left, top: b.top + Double(i) * step, right: b.right,
                                                     bottom: b.top + Double(i + 1) * step))
        }
    }

    static func isSpeakerTag(_ text: String) -> Bool {
        guard let last = text.trimmingCharacters(in: .whitespaces).last else { return false }
        return last == ":" || last == "："
    }
}
