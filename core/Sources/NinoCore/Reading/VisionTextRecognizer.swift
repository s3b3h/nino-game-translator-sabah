// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

#if canImport(Vision)
import CoreGraphics
import Foundation
import Vision

/// Apple Vision ile yazı okuyan gerçek okuyucu.
///
/// Vision kutuları sol alttan verir; burada Nino'nun sol üst düzenine çevrilir.
/// Not: bu dosya derlenir ama birim testi yoktur (gerçek görüntü gerekir).
public struct VisionTextRecognizer: TextRecognizer, Sendable {
    public var languages: [String]
    public var usesLanguageCorrection: Bool
    /// Neural Engine kullanılsın mı? Varsayılan hayır: Neural Engine'deki yazı tanıma arada bir sonsuza dek
    /// bekliyor (23 Kasım 00:29 ve 01:09; yerelde yeniden üretildi: ilk istek 14–70+ sn dönmedi). Ekran kartında
    /// aynı model aynı hızda çalışır (altyazı şeridi ortalama ~90 ms) ve takılmadı.
    public var usesNeuralEngine = false

    public init(languages: [String] = ["en-US"], usesLanguageCorrection: Bool = true) {
        self.languages = languages
        self.usesLanguageCorrection = usesLanguageCorrection
    }

    public func recognize(_ image: CGImage, in region: NormalizedRect) async throws -> [RecognizedLine] {
        try recognizeBlocking(image, in: region)
    }

    /// Eşzamanlı okuma: çağıran iş parçacığını Vision dönene dek tutar. Vision arada bir hiç dönmez; bu yüzden
    /// oyun okuması bunu kendi kuyruğunda süreli çağırır (`GameReading.VisionTextReader`). `canceller` isteği
    /// iptal etmeye çalışmak içindir (Vision kilitliyse iptal de dönmeyebilir).
    public func recognizeBlocking(_ image: CGImage, in region: NormalizedRect,
                                  canceller: VisionRequestCanceller? = nil) throws -> [RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        request.usesLanguageCorrection = usesLanguageCorrection
        request.preferBackgroundProcessing = false
        request.regionOfInterest = Self.visionRect(region)
        if !usesNeuralEngine { Self.avoidNeuralEngine(request) }

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        if canceller?.attach(request) == false { throw CancellationError() }
        defer { canceller?.detach() }
        try handler.perform([request])

        return (request.results ?? []).compactMap { observation in
            guard let best = observation.topCandidates(1).first else { return nil }
            // Kutu, regionOfInterest içinde oranlanmıştır; önce tüm kareye çevrilir.
            let roi = request.regionOfInterest
            let b = observation.boundingBox
            let full = CGRect(x: roi.minX + b.minX * roi.width,
                              y: roi.minY + b.minY * roi.height,
                              width: b.width * roi.width,
                              height: b.height * roi.height)
            return RecognizedLine(text: best.string, confidence: best.confidence, box: Self.ninoRect(full))
        }
    }

    /// İsteğin her aşamasını ekran kartına (yoksa işlemciye) bağlar; Neural Engine'e gitmez.
    public static func avoidNeuralEngine(_ request: VNRequest) {
        guard let stages = try? request.supportedComputeStageDevices else { return }
        for (stage, devices) in stages {
            let gpu = devices.first { if case .gpu = $0 { return true }; return false }
            let cpu = devices.first { if case .cpu = $0 { return true }; return false }
            if let d = gpu ?? cpu { request.setComputeDevice(d, for: stage) }
        }
    }

    /// Nino (sol üst) → Vision (sol alt).
    static func visionRect(_ r: NormalizedRect) -> CGRect {
        CGRect(x: r.x, y: 1 - r.y - r.height, width: r.width, height: r.height)
    }

    /// Vision (sol alt) → Nino (sol üst).
    static func ninoRect(_ r: CGRect) -> NormalizedRect {
        NormalizedRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
    }
}

/// Süren bir Vision isteğini başka iş parçacığından iptal etmeye yarar.
public final class VisionRequestCanceller: @unchecked Sendable {
    private let lock = NSLock()
    private var request: VNRequest?
    private var cancelled = false

    public init() {}

    /// İstek başlamadan iptal edildiyse `false`.
    func attach(_ r: VNRequest) -> Bool {
        lock.withLock {
            guard !cancelled else { return false }
            request = r
            return true
        }
    }

    func detach() { lock.withLock { request = nil } }

    public func cancel() {
        let r: VNRequest? = lock.withLock {
            cancelled = true
            return request
        }
        r?.cancel()
    }
}
#endif
