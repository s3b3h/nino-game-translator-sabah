// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import NinoCore
import SwiftUI
#if canImport(Translation)
import Translation
#endif

/// Apple'ın cihaz içi çevirisi, takılmaya dayanıklı: her istek en çok `deadline` bekler. Süre dolunca ya da hata
/// olunca oturum bırakılır, sonraki satır yeni oturumla çevrilir.
///
/// Neden: çekirdeğin zinciri süre sınırını bir görev grubuyla koyar. Grup çocuk görevlerin bitmesini bekler; iptale
/// cevap vermeyen bir `TranslationSession.translate` (ör. uygulama arka plandan dönünce) zinciri ve o satırı sonsuza
/// kadar bekletir. Kullanıcılar "bir süre sonra çeviri duruyor, yeniden başlatmak gerekiyor" diyordu. Burada bekleme
/// yapılandırılmamış görevlerle yarıştırılır: geç kalan istek bırakılır, beklenmez.
final class ResilientDeviceProvider: TranslationProvider, @unchecked Sendable {
    let name: String
    private let make: @Sendable () -> TranslationProvider?
    private let deadline: Duration
    private let lock = NSLock()
    private var current: TranslationProvider?

    init(name: String = "device", deadline: Duration = .milliseconds(2500), make: @escaping @Sendable () -> TranslationProvider?) {
        self.name = name
        self.deadline = deadline
        self.make = make
    }

    /// Bu cihazdaki Apple çevirisi: iOS 26+ çekirdeğin sağlayıcısı, iOS 18–25 uygulamadaki köprü; iOS 17'de yok.
    static func appleOnDevice() -> ResilientDeviceProvider? {
        if #available(iOS 26.0, *) { return ResilientDeviceProvider { makeOnDeviceTranslationProvider() } }
        #if canImport(Translation)
        if #available(iOS 18.0, *) { return ResilientDeviceProvider { DeviceTranslationBridge.shared } }
        #endif
        return nil
    }

    private func provider() -> TranslationProvider? {
        lock.withLock {
            if current == nil { current = make() }
            return current
        }
    }

    /// Bozulan oturumu bırakır (yalnız hâlâ o oturumsa).
    private func drop(_ p: TranslationProvider) {
        lock.withLock { if let c = current, c as AnyObject === p as AnyObject { current = nil } }
    }

    func translate(_ text: String, from source: String, to target: String) async throws -> String {
        guard let p = provider() else { throw TranslationProviderError.emptyResult }
        do {
            return try await Self.race(deadline: deadline) { try await p.translate(text, from: source, to: target) }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            drop(p)
            throw error
        }
    }

    /// İşi süreyle yarıştırır; süre dolunca ya da çağıran iptal edince iş beklenmeden hata döner.
    static func race<T: Sendable>(deadline: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        let box = OnceBox<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
                box.set(c)
                let job = Task {
                    do { box.resume(.success(try await work())) } catch { box.resume(.failure(error)) }
                }
                Task {
                    try? await Task.sleep(for: deadline)
                    if box.resume(.failure(TranslationProviderError.timeout)) { job.cancel() }
                }
            }
        } onCancel: {
            box.resume(.failure(CancellationError()))
        }
    }
}

/// Tek sefer devam ettirilen bekleme (ilk gelen sonuç kazanır).
final class OnceBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?
    private var early: Result<T, Error>?
    private var done = false

    func set(_ c: CheckedContinuation<T, Error>) {
        let pending: Result<T, Error>? = lock.withLock {
            if let early { self.early = nil; return early }
            continuation = c
            return nil
        }
        if let pending { c.resume(with: pending) }
    }

    /// İlk sonuçsa `true`.
    @discardableResult
    func resume(_ result: Result<T, Error>) -> Bool {
        let c: CheckedContinuation<T, Error>? = lock.withLock {
            guard !done else { return nil }
            done = true
            if let continuation { self.continuation = nil; return continuation }
            early = result
            return nil
        }
        c?.resume(with: result)
        return true
    }
}

#if canImport(Translation)
/// iOS 18–25 için Apple çevirisi: bu sürümlerde oturum yalnız bir görünümün `.translationTask`'ı içinde açılır. Kökteki
/// görünüm (`DeviceTranslationHost`) oturumu açık tutar, istekleri sırayla çevirir. Oturum yoksa istek hemen hata verir
/// (zincir sıradakine geçer). Dil modeli yoksa sistem ilk istekte indirmeyi sorar.
@available(iOS 18.0, *)
final class DeviceTranslationBridge: TranslationProvider, @unchecked Sendable {
    static let shared = DeviceTranslationBridge()
    let name = "device"

    struct Request: Sendable {
        let text: String
        let reply: OnceBox<String>
    }

    private struct Open {
        let id: UUID
        let source: String
        let target: String
        let sink: AsyncStream<Request>.Continuation
    }

    private let lock = NSLock()
    private var open: Open?

    func translate(_ text: String, from source: String, to target: String) async throws -> String {
        guard let o = lock.withLock({ open }), o.source == source, o.target == target else {
            throw TranslationProviderError.emptyResult
        }
        let reply = OnceBox<String>()
        return try await withCheckedThrowingContinuation { c in
            reply.set(c)
            if case .terminated = o.sink.yield(Request(text: text, reply: reply)) {
                reply.resume(.failure(TranslationProviderError.emptyResult))
            }
        }
    }

    /// Görünümün oturumu açıldı: istekler bu akıştan okunur (önceki akış kapanır).
    func open(id: UUID, source: String, target: String) -> AsyncStream<Request> {
        let (stream, sink) = AsyncStream<Request>.makeStream(bufferingPolicy: .bufferingNewest(16))
        let old = lock.withLock { () -> Open? in
            let o = open
            open = Open(id: id, source: source, target: target, sink: sink)
            return o
        }
        old?.sink.finish()
        return stream
    }

    /// Oturum kapandı (yalnız hâlâ açık olan oysa).
    func close(id: UUID) {
        let old = lock.withLock { () -> Open? in
            guard open?.id == id else { return nil }
            let o = open
            open = nil
            return o
        }
        old?.sink.finish()
    }
}

/// Kök görünüme takılır: iOS 18–25'te çeviri oturumunu açık tutar (iOS 26+ ve 17'de bir şey yapmaz).
struct DeviceTranslationHost: ViewModifier {
    @EnvironmentObject private var model: AppModel

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
        } else if #available(iOS 18.0, *) {
            content.modifier(BridgeTask(source: model.settings.sourceLanguage,
                                        target: Languages.normalized(model.settings.targetLanguage)))
        } else {
            content
        }
    }
}

@available(iOS 18.0, *)
private struct BridgeTask: ViewModifier {
    let source: String
    let target: String
    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .translationTask(configuration) { session in
                let id = UUID()
                let bridge = DeviceTranslationBridge.shared
                // Oturum, çevirmenin kullandığı dil kodlarıyla açılır (zincir aynı kodlarla sorar).
                for await request in bridge.open(id: id, source: source, target: target) {
                    do {
                        request.reply.resume(.success(try await session.translate(request.text).targetText))
                    } catch {
                        request.reply.resume(.failure(error))
                    }
                }
                bridge.close(id: id)
            }
            .onAppear { configure() }
            .onChange(of: target) { _, _ in configure() }
            .onChange(of: source) { _, _ in configure() }
    }

    private func configure() {
        configuration = TranslationSession.Configuration(source: Locale.Language(identifier: source),
                                                         target: Locale.Language(identifier: target))
    }
}
#endif
