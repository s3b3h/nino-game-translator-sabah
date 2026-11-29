// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation

// MARK: - Simge metni düzeltme (§4.5)

extension GameReading {
    public enum IconText {
        /// Yan yana tekrarı teke inen simgeler.
        static let collapsible: Set<String> = [
            "✕", "×", "⨯", "✖", "○", "◯", "●", "□", "▢", "◻", "■", "△", "▲", "⨂", "✜", "▦", "◆",
            "L1", "L2", "L3", "R1", "R2", "R3", "OPTIONS", "TOUCHPAD",
        ]

        /// `13)` → `L3`, `(R3` → `R3`, `(C1` → `L1`; yan yana aynı simge teke iner.
        public static func fix(_ text: String) -> String {
            var out: [String] = []
            for word in Text.words(text) {
                let w = normalize(word)
                if let last = out.last, last == w, collapsible.contains(w) { continue }
                out.append(w)
            }
            return out.joined(separator: " ")
        }

        static func normalize(_ word: String) -> String {
            let open: Set<Character> = ["(", "["], close: Set<Character> = [")", "]"]
            var core = Substring(word)
            var bracket = false
            if let f = core.first, open.contains(f) { core = core.dropFirst(); bracket = true }
            if let l = core.last, close.contains(l) { core = core.dropLast(); bracket = true }
            let c = String(core)
            switch c {
            case "L3", "l3", "I3": return "L3"
            case "13": return bracket ? "L3" : word
            case "R3": return "R3"
            case "C1": return bracket ? "L1" : word
            default: return word
            }
        }
    }
}

// MARK: - OCR (§4.1–4.3)

extension GameReading {
    /// Satır parçaları arasındaki geniş boşluğa ne konacağı.
    public enum GapIcon: Sendable {
        /// Hiçbir şey (yalnız boşluk).
        case none
        /// Sabit yer tutucu (testler `●`).
        case placeholder(String)
        /// Görüntüden tanı.
        case recognizer(IconRecognizer)
    }

    public struct OCR: Sendable {
        public var reader: TextReader
        public var minConfidence: Float = 0.5
        public var gapIcon: GapIcon = .none

        public init(reader: TextReader, minConfidence: Float = 0.5, gapIcon: GapIcon = .none) {
            self.reader = reader; self.minConfidence = minConfidence; self.gapIcon = gapIcon
        }

        /// Alanı okur; satırlar alan içi kutulu, üstten sıralı.
        public func read(_ frame: Frame, area: Box, deep: Bool, scale: Double = 1) async throws -> [Line] {
            var raw = try await reader.read(frame, area: area, scale: scale)
            if raw.isEmpty, deep {
                // Ortadaki %40 şerit, sonra bütün alan; sırayla, 2 kat.
                let strip = Box(left: 0.30, top: 0, right: 0.70, bottom: 1)
                let stripLines = try await reader.read(frame, area: strip.mapped(into: area), scale: 2)
                if !stripLines.isEmpty {
                    raw = stripLines.map { Line($0.text, confidence: $0.confidence, box: $0.box?.mapped(into: strip)) }
                } else {
                    raw = try await reader.read(frame, area: area, scale: 2)
                }
            }
            let aspect = Double(frame.pixelWidth) * area.width / max(1, Double(frame.pixelHeight) * area.height)
            return clean(raw, aspect: aspect, frame: frame, area: area)
        }

        func clean(_ raw: [Line], aspect: Double, frame: Frame?, area: Box) -> [Line] {
            let kept = raw.compactMap { line -> Line? in
                guard line.confidence >= minConfidence else { return nil }
                let t = IconText.fix(line.text.trimmingCharacters(in: .whitespacesAndNewlines))
                return t.isEmpty ? nil : Line(t, confidence: line.confidence, box: line.box)
            }
            return Self.mergeFragments(kept, aspect: aspect) { gap in
                switch gapIcon {
                case .none: return nil
                case let .placeholder(s): return s
                case let .recognizer(r):
                    guard let frame else { return nil }
                    return r.icon(in: frame, box: gap.mapped(into: area), strict: false)
                }
            }
            .sorted { ($0.box?.top ?? 2) < ($1.box?.top ?? 2) }
        }

        /// Vision'ın simge yerinde böldüğü satır parçalarını birleştirir (§4.2).
        static func mergeFragments(_ lines: [Line], aspect: Double, icon: (Box) -> String?) -> [Line] {
            let boxed = lines.filter { $0.box != nil }.sorted { $0.box!.left < $1.box!.left }
            var rows: [(parts: [Line], box: Box)] = []
            for frag in boxed {
                let b = frag.box!
                var joined = false
                for i in rows.indices {
                    let last = rows[i].parts.last!.box!
                    let hMax = max(b.height, last.height), hMin = min(b.height, last.height)
                    guard hMin >= hMax / 2 else { continue }
                    guard abs(b.midY - last.midY) < 0.45 * hMax else { continue }
                    let gap = (b.left - rows[i].box.right) * aspect
                    guard gap > -0.01, gap < 4 * hMax else { continue }
                    // Tabela yazısı (`NO ALCOHOL`) yandaki konuşma satırına katılmaz.
                    guard !Filters.signBesideSentence(rows[i].parts.map(\.text).joined(separator: " "), frag.text) else { continue }
                    var add = frag
                    if gap > 0.9 * hMax {
                        let gapBox = Box(left: rows[i].box.right, top: min(b.top, last.top),
                                         right: b.left, bottom: max(b.bottom, last.bottom))
                        if let s = icon(gapBox) { add.text = s + " " + frag.text }
                    }
                    rows[i].parts.append(add)
                    rows[i].box = rows[i].box.union(b)
                    joined = true
                    break
                }
                if !joined { rows.append(([frag], b)) }
            }
            var out = rows.map { row -> Line in
                guard row.parts.count > 1 else { return row.parts[0] }
                let text = IconText.fix(row.parts.map(\.text).joined(separator: " "))
                return Line(text, confidence: row.parts.map(\.confidence).min() ?? 0, box: row.box)
            }
            out += lines.filter { $0.box == nil }
            return out
        }
    }
}

// MARK: - Vision okuyucusu

#if canImport(Vision)
extension GameReading {
    /// NinoCore'un `VisionTextRecognizer`'ını sarar: alanı keser, kesilen görüntünün
    /// tamamını okur; kutular alan içi orandır.
    ///
    /// Vision eşzamanlıdır ve arada bir hiç dönmez (23 Kasım: TextRecognition içinde sonsuz bekleme). Bu yüzden
    /// çağrı Swift'in ortak iş parçacıklarında değil kendi kuyruğunda yapılır. Takılan iş parçacığı terk edilir
    /// (iptal edilmez), okuma hattını tutmaz. Neural Engine kullanılmaz (`VisionTextRecognizer.usesNeuralEngine`).
    public struct VisionTextReader: TextReader {
        public var languages: [String]
        public var usesLanguageCorrection: Bool
        /// Bekçisiz kullanımda en uzun bekleme (uygulamada bekçinin süresi çok daha kısadır).
        public var timeoutSeconds: Double = 60
        public init(languages: [String] = ["en-US"], usesLanguageCorrection: Bool = true) {
            self.languages = languages; self.usesLanguageCorrection = usesLanguageCorrection
        }

        /// Vision `timeoutSeconds` içinde dönmedi (çağrı terk edildi).
        public struct VisionTimeout: Error {}

        /// Kullanıcıya dönük öncelik: arka plan/utility önceliğindeki Vision istekleri ölçümde 5–10 kat yavaş.
        static let queue = DispatchQueue(label: "nino.vision.text", qos: .userInitiated, attributes: .concurrent)

        public func read(_ frame: Frame, area: Box, scale: Double) async throws -> [Line] {
            guard let image = frame.crop(area, scale: scale) else { return [] }
            let recognizer = VisionTextRecognizer(languages: languages, usesLanguageCorrection: usesLanguageCorrection)
            let box = UncheckedImage(image)
            // Süreçteki bütün yazı tanıma istekleri tek sıradan geçer; altyazı önce.
            _ = await VisionLane.shared.acquire(.subtitle)
            defer { VisionLane.shared.release() }
            // İptal edilmez: yarıda kesilen Vision isteği iç kuyruğu bozabilir; takılırsa bu çağrı terk edilir.
            // Bekçisiz kullanımda da (testler, araçlar) en çok `timeoutSeconds` beklenir; hiçbir şey sonsuza dek asılmaz.
            let once = GuardedTextReader.Once<[RecognizedLine]>()
            let limit = timeoutSeconds
            let lines: [RecognizedLine] = try await withCheckedThrowingContinuation { c in
                once.set(c)
                Self.queue.async {
                    _ = once.resume(Result {
                        try recognizer.recognizeBlocking(box.image, in: NormalizedRect(x: 0, y: 0, width: 1, height: 1))
                    })
                }
                Self.queue.asyncAfter(deadline: .now() + limit) { _ = once.resume(.failure(VisionTimeout())) }
            }
            return lines.map { Line($0.text, confidence: $0.confidence, box: Box($0.box)) }
        }

        private struct UncheckedImage: @unchecked Sendable {
            let image: CGImage
            init(_ image: CGImage) { self.image = image }
        }
    }
}
#endif

// MARK: - Vision takılma bekçisi (§4.6)

extension GameReading {
    public enum WatchdogError: Error, Equatable {
        /// Sıra kalabalık ya da okuma süresinde dönmedi; bu kare atlandı.
        case busy
        /// İşlemci kipinde bile okuma 45 sn'yi aştı; hat yeniden kurulmalı.
        case stuck
    }

    /// Bu süreçteki Vision'ın durumu. Bir kez takılınca (okuma süresinde dönmedi) Vision'ın iç seri kuyruğu kilitli
    /// kalır ve aynı süreçteki sonraki Vision çağrıları da takılır; uygulama yeniden açılana dek süreç içi Vision'a
    /// gidilmez. Altyazı ve telefon okuyucuları aynı nesneyi paylaşır.
    public final class InProcessVision: @unchecked Sendable {
        private let lock = NSLock()
        private var hung = false
        public init() {}
        public var isHung: Bool { lock.withLock { hung } }
        /// İlk işaretlemede `true`.
        @discardableResult
        public func markHung() -> Bool {
            lock.withLock {
                guard !hung else { return false }
                hung = true
                return true
            }
        }
    }

    /// Okumalar tek sıradan geçer. Her okumanın süresi vardır: süre dolunca beklenmez, kare atlanır (`busy`) ve
    /// takılan çağrı terk edilir. Asıl okuyucu (süreç içi Vision) takılınca okumalar kalıcı olarak yedeğe (ayrı süreç)
    /// geçer; yedek yoksa işlemciye.
    public actor GuardedTextReader: TextReader {
        public enum Mode: Equatable, Hashable, Sendable { case primary, fallback, cpuOnly }

        public struct Limits: Sendable {
            public var waitMs = 4_000
            public var busyMs = 8_000
            public var cpuExtraWaitMs = 1_000
            public var stuckMs = 45_000
            public var pollMs = 50
            /// Isınmış asıl okuyucunun bir okuması en çok bu kadar sürer; dolunca asıl okuyucu bırakılır.
            public var readTimeoutMs = 2_500
            /// Asıl okuyucunun ilk başarılı okumasına dek (Vision modelleri yükleniyor).
            public var coldReadTimeoutMs = 12_000
            /// Yedek okuyucunun bir okuması (yedek kendi sınırında süreci öldürüp yeniden açar).
            public var fallbackTimeoutMs = 4_000
            public var cpuTimeoutMs = 6_000
            public init() {}
        }

        /// Bekçinin bildirdikleri (günlük ve teşhis için).
        public enum Event: Equatable, Sendable {
            /// Asıl okuyucu `ms` içinde dönmedi; okumalar `to` kipine geçti.
            case primaryHung(ms: Int, to: Mode, read: ReadInfo)
            /// Yedek okuyucu `ms` içinde dönmedi; kare atlandı.
            case fallbackHung(ms: Int, read: ReadInfo)
            /// İşlemci okuyucusu `ms` içinde dönmedi; kare atlandı.
            case cpuHung(ms: Int, read: ReadInfo)
            /// Terk edilen bir çağrı sonunda döndü (Vision kilitli değil, yalnız yavaşmış).
            case lateReturn(mode: Mode, ms: Int)
        }

        /// Takılan okumanın kimliği (yeniden üretmek için): türü, alanı (kare içi oran), kesilen görüntünün boyu.
        /// `frame` karşılaştırmaya girmez; kesilen görüntüyü kaydetmek için (`frame.crop(area, scale:)`).
        public struct ReadInfo: Equatable, Sendable {
            public var kind: String?
            public var area: Box
            public var scale: Double
            public var pixelWidth: Int
            public var pixelHeight: Int
            public var frame: Frame?

            public init(kind: String?, area: Box, scale: Double, frame: Frame?) {
                self.kind = kind; self.area = area; self.scale = scale; self.frame = frame
                let w = Double(frame?.pixelWidth ?? 0) * area.width * scale
                let h = Double(frame?.pixelHeight ?? 0) * area.height * scale
                pixelWidth = max(0, Int(w.rounded())); pixelHeight = max(0, Int(h.rounded()))
            }

            public static func == (a: ReadInfo, b: ReadInfo) -> Bool {
                a.kind == b.kind && a.area == b.area && a.scale == b.scale
                    && a.pixelWidth == b.pixelWidth && a.pixelHeight == b.pixelHeight
            }
        }

        /// Kapıyı tutan okuma ne kadardır sürüyor → ne yapılır.
        public enum Verdict: Equatable, Sendable { case busy, switchToFallback, switchToCPU, stuck }

        public static func verdict(holderElapsedMs e: Int, mode: Mode, hasFallback: Bool, limits: Limits = Limits()) -> Verdict {
            switch mode {
            case .primary, .fallback:
                if e < limits.busyMs { return .busy }
                return hasFallback && mode == .primary ? .switchToFallback : .switchToCPU
            case .cpuOnly:
                return e < limits.stuckMs ? .busy : .stuck
            }
        }

        public private(set) var mode: Mode = .primary
        private let primary: TextReader
        private let fallback: TextReader?
        private let cpu: TextReader
        private let clock: Clock
        private let sleep: @Sendable (Int) async -> Void
        private let limits: Limits
        private let vision: InProcessVision
        private var holder: (id: Int, since: Int, mode: Mode)?
        private var nextID = 1
        private var primaryWarm = false
        /// Süresi dolup terk edilen, henüz dönmemiş çağrılar (kip başına en çok bir tane birikir).
        private var abandoned: Set<Mode> = []
        private var onEvent: (@Sendable (Event) -> Void)?
        /// Takılma bildirildi mi (köşe okuması görünce hattı yeniden kurar).
        public private(set) var stuckFlag = false

        /// `vision`: süreç içi Vision'ın paylaşılan durumu (asıl ve işlemci okuyucusu süreç içi Vision'dır).
        public init(primary: TextReader, fallback: TextReader? = nil, cpu: TextReader? = nil,
                    clock: Clock, limits: Limits = Limits(), vision: InProcessVision = InProcessVision(),
                    sleep: @escaping @Sendable (Int) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0) * 1_000_000) }) {
            self.primary = primary; self.fallback = fallback; self.cpu = cpu ?? primary
            self.clock = clock; self.limits = limits; self.vision = vision; self.sleep = sleep
        }

        public func clearStuckFlag() { stuckFlag = false }

        public func setEventHandler(_ h: (@Sendable (Event) -> Void)?) { onEvent = h }

        /// Süreç içi Vision takıldıysa (bu ya da paylaşan başka okuyucu fark etti) asıl okuyucu bir daha kullanılmaz.
        public var primaryRetired: Bool { vision.isHung }

        public func read(_ frame: Frame, area: Box, scale: Double) async throws -> [Line] {
            if mode == .primary, vision.isHung { mode = fallback != nil ? .fallback : .cpuOnly }
            if holder != nil {
                let wait = limits.waitMs + (mode == .cpuOnly ? limits.cpuExtraWaitMs : 0)
                let start = clock.nowMs
                while holder != nil, clock.nowMs - start < wait { await sleep(limits.pollMs) }
                if let h = holder {
                    switch Self.verdict(holderElapsedMs: clock.nowMs - h.since, mode: mode, hasFallback: fallback != nil, limits: limits) {
                    case .busy: throw WatchdogError.busy
                    case .switchToFallback:
                        vision.markHung()
                        mode = .fallback; holder = nil
                    case .switchToCPU:
                        // Süreç içi Vision kilitliyse işlemci okuyucusu da takılır; yedek varken ona dönülmez.
                        if vision.isHung, fallback != nil { throw WatchdogError.busy }
                        if h.mode == .primary { vision.markHung() }
                        mode = .cpuOnly; holder = nil
                    case .stuck: holder = nil; stuckFlag = true; throw WatchdogError.stuck
                    }
                }
            }
            let usedMode = mode
            // Terk edilen çağrı dönmeden aynı okuyucuya yenisi gönderilmez (takılan iş parçacıkları birikmesin).
            if abandoned.contains(usedMode) { throw WatchdogError.busy }
            let id = nextID
            nextID += 1
            holder = (id, clock.nowMs, usedMode)
            defer {
                if holder?.id == id { holder = nil }
            }
            let reader: TextReader = usedMode == .primary ? primary : (usedMode == .fallback ? (fallback ?? cpu) : cpu)
            let timeout = timeoutMs(usedMode)
            let started = DispatchTime.now().uptimeNanoseconds
            let returned = Flag()
            do {
                let lines = try await Self.withDeadline(ms: timeout) {
                    try await reader.read(frame, area: area, scale: scale)
                } late: { [weak self] in
                    returned.set()
                    let ms = Int((DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
                    Task { await self?.lateReturned(usedMode, ms: ms) }
                }
                if usedMode == .primary { primaryWarm = true }
                return lines
            } catch is DeadlineExceeded {
                // Terk edilen çağrı bu satıra gelmeden döndüyse (iptal edilince hemen dönen okuyucu) birikmiş sayılmaz.
                let info = ReadInfo(kind: ReadLabel.current, area: area, scale: scale, frame: frame)
                timedOut(usedMode, ms: timeout, alreadyReturned: returned.isSet, read: info)
                throw WatchdogError.busy
            }
        }

        /// Eski arayüz: asıl okuyucu takıldıktan sonra ona dönülmez (süreç içi Vision kilitli kalır).
        public func primaryRecovered() {
            if mode == .fallback, !vision.isHung { mode = .primary }
        }

        private func timeoutMs(_ m: Mode) -> Int {
            switch m {
            case .primary: return primaryWarm ? limits.readTimeoutMs : max(limits.readTimeoutMs, limits.coldReadTimeoutMs)
            case .fallback: return fallback == nil ? limits.cpuTimeoutMs : limits.fallbackTimeoutMs
            case .cpuOnly: return limits.cpuTimeoutMs
            }
        }

        private func timedOut(_ m: Mode, ms: Int, alreadyReturned: Bool, read: ReadInfo) {
            if !alreadyReturned { abandoned.insert(m) }
            switch m {
            case .primary:
                vision.markHung()
                if mode == .primary { mode = fallback != nil ? .fallback : .cpuOnly }
                onEvent?(.primaryHung(ms: ms, to: mode, read: read))
            case .fallback:
                onEvent?(fallback == nil ? .cpuHung(ms: ms, read: read) : .fallbackHung(ms: ms, read: read))
            case .cpuOnly:
                onEvent?(.cpuHung(ms: ms, read: read))
            }
        }

        private func lateReturned(_ m: Mode, ms: Int) {
            guard abandoned.remove(m) != nil else { return }
            onEvent?(.lateReturn(mode: m, ms: ms))
        }

        // MARK: Süreli çağrı

        struct DeadlineExceeded: Error {}

        final class Flag: @unchecked Sendable {
            private let lock = NSLock()
            private var value = false
            func set() { lock.withLock { value = true } }
            var isSet: Bool { lock.withLock { value } }
        }

        /// `op`'u ayrı görevde başlatır; `ms` içinde dönmezse `DeadlineExceeded` atar ve görevi terk eder. Görev iptal
        /// edilmez: yarıda iptal edilen Vision isteği Vision'ın iç kuyruğunu bozabilir; dönene dek kendi hâline bırakılır.
        /// Terk edilen görev sonunda dönerse `late` çağrılır. (Görev grubu kullanılmaz: grup, takılan çocuğu bekler.)
        static func withDeadline<T: Sendable>(ms: Int, _ op: @escaping @Sendable () async throws -> T,
                                              late: @escaping @Sendable () -> Void) async throws -> T {
            let once = Once<T>()
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
                    once.set(c)
                    let work = Task.detached {
                        let r: Result<T, Error>
                        do { r = .success(try await op()) } catch { r = .failure(error) }
                        if !once.resume(r) { late() }
                    }
                    let timer = Task.detached {
                        try? await Task.sleep(nanoseconds: UInt64(max(0, ms)) * 1_000_000)
                        guard !Task.isCancelled else { return }
                        _ = once.resume(.failure(DeadlineExceeded()))
                    }
                    _ = work
                    once.track(timer: timer)
                }
            } onCancel: {
                _ = once.resume(.failure(CancellationError()))
            }
        }

        /// Devamı tam bir kez sürdürür; ilk sürdürmede zamanlayıcıyı durdurur.
        final class Once<T>: @unchecked Sendable {
            private let lock = NSLock()
            private var cont: CheckedContinuation<T, Error>?
            private var early: Result<T, Error>?
            private var done = false
            private var tasks: [Task<Void, Never>] = []

            func set(_ c: CheckedContinuation<T, Error>) {
                let r: Result<T, Error>? = lock.withLock {
                    if let e = early { early = nil; return e }
                    cont = c
                    return nil
                }
                if let r { c.resume(with: r) }
            }

            func track(timer: Task<Void, Never>) {
                let finished: Bool = lock.withLock {
                    if done { return true }
                    tasks = [timer]
                    return false
                }
                if finished { timer.cancel() }
            }

            /// İlk sonuçsa `true`.
            func resume(_ r: Result<T, Error>) -> Bool {
                var c: CheckedContinuation<T, Error>?
                var t: [Task<Void, Never>] = []
                let first: Bool = lock.withLock {
                    guard !done else { return false }
                    done = true
                    c = cont
                    cont = nil
                    if c == nil { early = r }
                    t = tasks
                    tasks = []
                    return true
                }
                guard first else { return false }
                c?.resume(with: r)
                for task in t { task.cancel() }
                return true
            }
        }
    }
}

// MARK: - Okumanın türü (teşhis)

extension GameReading {
    /// Okumayı başlatanın türü ("köşe" gibi); bekçi takılmayı bildirirken yazar. Görev yerelidir.
    public enum ReadLabel {
        @TaskLocal public static var current: String?
    }

    /// Okumaları bir türle işaretler (aynı bekçiyi paylaşan okuyucuları ayırmak için).
    public struct LabeledTextReader: TextReader {
        public let base: TextReader
        public let label: String
        public init(base: TextReader, label: String) { self.base = base; self.label = label }

        public func read(_ frame: Frame, area: Box, scale: Double) async throws -> [Line] {
            try await ReadLabel.$current.withValue(label) { try await base.read(frame, area: area, scale: scale) }
        }
    }
}

// MARK: - Değişen saat yazısı (arama kartı sayacı)

extension GameReading {
    /// Arama kartının sayacı ("00:05" ya da "Kirk 00:05") her saniye değişir; okunan alanın izi bu yüzden her saniye
    /// değişip yeni okuma tetikler. Son okumada yalnız saat olan kısa satırlar izden çıkarılır (karartılır): alanın
    /// geri kalanı değişince okunur, yalnız sayaç ilerleyince okunmaz. Altyazıdaki saat ("Meet me at 10:30") dokunulmaz.
    public enum TickingClock {
        static let pattern = #"^(\S+\s+)?\d{1,2}:\d{2}$"#

        public static func isClockLine(_ text: String) -> Bool {
            Text.regex(pattern, text.trimmingCharacters(in: .whitespaces))
        }

        /// Kare içi oranla karartılacak kutular (alan içi satır kutularından).
        public static func masks(_ lines: [Line], area: Box) -> [Box] {
            lines.compactMap { l -> Box? in
                guard isClockLine(l.text), let b = l.box else { return nil }
                let padX = b.width * 0.15, padY = b.height * 0.25
                return Box(left: max(0, b.left - padX), top: max(0, b.top - padY),
                           right: min(1, b.right + padX), bottom: min(1, b.bottom + padY)).mapped(into: area)
            }
        }

        /// İz alınacak kare: saat satırları karartılmış.
        public static func fingerprintFrame(_ frame: Frame, lastLines: [Line], area: Box) -> Frame {
            masks(lastLines, area: area).reduce(frame) { MaskedFrame($0, mask: $1) }
        }
    }
}

// MARK: - Tek sıra (süreçteki bütün Vision yazı tanıma istekleri)

extension GameReading {
    /// Süreçte aynı anda en çok bir Vision yazı tanıma isteği çalışır. Sıra önceliklidir: altyazı, sonra telefon/kart,
    /// en son oyun tanıma. Arka plan okuması sıra doluysa beklemez, kareyi atlar.
    public final class VisionLane: @unchecked Sendable {
        public static let shared = VisionLane()

        public enum Priority: Int, Comparable, Sendable {
            case subtitle = 0, normal = 1, background = 2
            public static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
        }

        private let lock = NSLock()
        private var busy = false
        private var waiters: [(priority: Priority, seq: Int, cont: CheckedContinuation<Void, Never>)] = []
        private var seq = 0

        public init() {}

        /// Sırayı alır. `background` sıra doluysa beklemez: `false` döner (çağıran okumaz).
        @discardableResult
        public func acquire(_ priority: Priority) async -> Bool {
            let immediate: Bool? = lock.withLock {
                if !busy { busy = true; return true }
                return priority == .background ? false : nil
            }
            if let immediate { return immediate }
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                let run: Bool = lock.withLock {
                    if !busy { busy = true; return true }
                    seq += 1
                    waiters.append((priority, seq, c))
                    return false
                }
                if run { c.resume() }
            }
            return true
        }

        public func release() {
            let next: CheckedContinuation<Void, Never>? = lock.withLock {
                guard let i = waiters.indices.min(by: {
                    (waiters[$0].priority, waiters[$0].seq) < (waiters[$1].priority, waiters[$1].seq)
                }) else { busy = false; return nil }
                return waiters.remove(at: i).cont // sıra el değiştirir, `busy` açık kalır
            }
            next?.resume()
        }

        /// Testler için.
        public var isBusy: Bool { lock.withLock { busy } }
        public var waiting: Int { lock.withLock { waiters.count } }
    }

    /// Başka bir Vision okuyucusunu tek sıraya sokar (telefon, oyun tanıma).
    public struct LaneTextReader: TextReader {
        public let base: TextReader
        public let priority: VisionLane.Priority
        public let lane: VisionLane
        public init(base: TextReader, priority: VisionLane.Priority, lane: VisionLane = .shared) {
            self.base = base; self.priority = priority; self.lane = lane
        }

        public func read(_ frame: Frame, area: Box, scale: Double) async throws -> [Line] {
            guard await lane.acquire(priority) else { throw WatchdogError.busy }
            defer { lane.release() }
            return try await base.read(frame, area: area, scale: scale)
        }
    }
}

// MARK: - Telefon maskesi altyazıyı kesmez

extension GameReading {
    /// Telefon maskesi telefonun altına 0,15'e (en çok 0,85'e) uzar. Okuma alanı yukarı taşınınca (GTA 6: üst 0,782)
    /// bu uzantı altyazının ilk satırının üst yarısını karartıyordu; Vision yarım harflerden uydurma okuyordu
    /// (23 Kasım 03:40: "just gonna take off with" → "just yura cane eif with"; yerelde aynı maskeyle yeniden üretildi).
    /// O karede telefon bulucu kadının koyu giysisini telefon sandı (kutu 0,558–0,755 × 0,415–0,852); kutunun altı da
    /// okuma alanına giriyordu. Kural: telefon okuma alanının üstünde başlıyorsa maske okuma alanının üst kenarında
    /// durur (altyazı satırı hiç kararmaz); telefon okuma alanının içinde başlıyorsa maske olduğu gibi kalır.
    public enum PhoneMaskClip {
        public static func mask(_ phone: PhoneContext, area: Box) -> Box? {
            guard var m = phone.maskBox else { return nil }
            if let b = phone.box, b.top < area.top, m.bottom > area.top { m.bottom = area.top }
            return m.bottom > m.top ? m : nil
        }
    }
}
