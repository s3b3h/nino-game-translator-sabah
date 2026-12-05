// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreMotion
import SwiftUI
import Translation
import UIKit

/// Ana ekran (Mac ana penceresinin mobil hâli): koyu lacivert zemin, başlık, salon sahnesi (fiş prize takılınca
/// çeviri başlar), sol altta Nino'ya Sor, en altta durum şeridi.
struct HomeScreen: View {
    @EnvironmentObject private var model: AppModel
    @Binding var path: [Route]
    /// Kurulumdan açılan "PS5'siz önizleme": yalnız demo, kısa yol yok.
    var demoOnly = false
    var onClose: (() -> Void)?

    @State private var fullScreen = false
    @State private var roomPrompt = false
    @StateObject private var sideways = SidewaysWatcher()
    @Environment(\.layoutDirection) private var interfaceDirection

    enum Phase { case notPaired, ready, connecting, live }

    private var phase: Phase {
        if model.isDemo { return .live }
        if model.isRunning { return model.link == .streaming ? .live : .connecting }
        if model.isStarting { return .connecting }
        return model.canStart ? .ready : .notPaired
    }

    private var onPhone: Bool { model.isDemo || model.settings.output.showsOnPhone }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.isPad ? 16 : 6)
            GeometryReader { area in
                ScrollView(.vertical, showsIndicators: false) {
                    middle(area.size)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: area.size.height)
                }
            }
            .overlay(alignment: .bottomLeading) { if DS.isPad { assistant } }
            HomeStrip(phase: phase, interactive: !demoOnly, showsAssistant: showsAssistant) { path.append($0) }
        }
        .foregroundStyle(HomeStyle.text)
        .background(HomeBackground())
        .toolbar(.hidden, for: .navigationBar)
        .animation(.easeOut(duration: 0.25), value: phase)
        .task(id: model.settings.targetLanguage) { await model.refreshTranslationStatus() }
        .fullScreenCover(isPresented: $fullScreen, onDismiss: { sideways.disarm() }) {
            SubtitleScreen().withAppModel()
        }
        .onChange(of: model.isRunning) { _, running in
            if running && onPhone { fullScreen = true }
        }
        .onChange(of: watchSideways, initial: true) { _, on in
            if on { sideways.start { if !fullScreen { fullScreen = true } } } else { sideways.stop() }
        }
        .onDisappear { sideways.stop() }
        .onAppear(perform: askRoomNameIfNeeded)
        .onChange(of: model.coachTourDone) { _, _ in askRoomNameIfNeeded() }
        .sheet(isPresented: $roomPrompt) {
            RoomNamePrompt(suggestion: RoomSign.suggestedName(deviceName: UIDevice.current.name)).withAppModel()
        }
        #if DEBUG
        // Ekran denemesi: NINO_SCREENSHOT_FULLSCREEN=1 ile yatay altyazı ekranı doğrudan açılır.
        .onAppear { if ProcessInfo.processInfo.environment["NINO_SCREENSHOT_FULLSCREEN"] != nil { fullScreen = true } }
        // NINO_SCREENSHOT_ROOM=<ad>: oyun odası tabelası bu adla açık.
        .onAppear {
            if let name = ProcessInfo.processInfo.environment["NINO_SCREENSHOT_ROOM"] {
                model.settings.roomName = RoomSign.cleaned(name)
                model.settings.roomSign = true
            }
        }
        // NINO_SCREENSHOT_DEMO=1: fiş takılı hâli (demo) ekran denemesi için açılışta başlar.
        .task {
            guard ProcessInfo.processInfo.environment["NINO_SCREENSHOT_DEMO"] != nil, !model.isDemo else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            model.startDemo()
        }
        #endif
    }

    // MARK: Başlık

    /// Mac başlığı: solda logo, "Nino / GAME TRANSLATOR" ve sürüm; sağda Geçmiş ve Ayarlar.
    private var header: some View {
        HStack(spacing: 10) {
            HomeBrand(compact: !DS.isPad)
            Spacer(minLength: 0)
            if demoOnly {
                Button { model.stopDemo(); onClose?() } label: {
                    Text(L("common.close"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(HomeStyle.text)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Capsule().fill(HomeStyle.glass))
                        .overlay(Capsule().strokeBorder(HomeStyle.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)
            } else {
                HomeRoundButton(symbol: "clock.arrow.circlepath", label: L("settings.history")) { path.append(.history) }
                // Profil ve ayarlar tek kapıdan: turun son adımı bu düğmeyi gösterir.
                HomeRoundButton(symbol: "gearshape.fill", label: L("settings.title")) { path.append(.settings) }
                    .tourAnchor(.profile)
            }
        }
    }

    // MARK: Orta alan

    /// Sahne Mac'teki gibi kalan alanın ortasında durur; alttaki kartlar sığmazsa alan kayar.
    private func middle(_ size: CGSize) -> some View {
        let width = sceneWidth(size)
        return VStack(spacing: DS.Space.gap) {
            if !demoOnly { topCards.readableColumn() }
            Spacer(minLength: 4)
            if showsRoomSign { roomSign(width) }
            LivingRoomScene(xbox: model.isXbox,
                            active: model.isDemo || model.isRunning || model.isStarting,
                            streaming: phase == .live,
                            line: model.currentLine,
                            source: model.isDemo ? model.demoLine?.source : nil,
                            problem: phase == .connecting ? model.problemText : nil,
                            badge: model.isDemo ? L("demo.badge") : L("home.live.badge"),
                            // Çeviri açıkken salon Mac'teki oyun ışığıyla (pembe-mavi LED, mor-turuncu ekran) yanar.
                            gtaMode: true,
                            downloads: model.downloadTotal,
                            hint: L(hintKey),
                            onToggle: toggle,
                            onOpenTV: { fullScreen = true })
                .frame(width: width)
                .tourAnchor(.start)
            underScene.frame(width: width)
            extras.readableColumn()
            Spacer(minLength: 4)
        }
        .padding(.horizontal, DS.isPad ? DS.Space.screen : 10)
        .padding(.top, 8)
        // Sol alttaki robota yer.
        .padding(.bottom, showsAssistant && DS.isPad ? 78 : 12)
    }

    /// Sahne eni: ekran eni ile kalan yüksekliğin küçüğü (sahne hep sığar, hiç taşmaz).
    private func sceneWidth(_ size: CGSize) -> CGFloat {
        let side: CGFloat = DS.isPad ? DS.Space.screen : 10
        let byWidth = max(200, size.width - 2 * side)
        let reserved: CGFloat = (DS.isPad ? 0 : 44) + 24 + (showsAssistant ? 78 : 12) + 20 + (showsRoomSign ? 36 : 0)
        let byHeight = (size.height - reserved) * SceneGeometry.width / SceneGeometry.height
        return min(byWidth, max(min(byWidth, 320), byHeight), 1400)
    }

    // MARK: Oyun odası tabelası

    private var showsRoomSign: Bool { model.settings.roomSign && !model.settings.roomName.isEmpty }

    /// Tabela TV'nin tam üstünde ortalı durur (sahne soldan sağa çizilir; TV sahnenin ortasında değil).
    private func roomSign(_ width: CGFloat) -> some View {
        let g: SceneGeometry = model.isXbox ? .xbox : .ps5
        let tvWidth = g.frame.width / SceneGeometry.width * width
        let tvCenter = g.frame.midX / SceneGeometry.width
        return GamingRoomSign(name: model.settings.roomName,
                              lit: model.isDemo || model.isRunning || model.isStarting,
                              tvWidth: tvWidth)
            .frame(width: tvWidth)
            .offset(x: (tvCenter - 0.5) * width)
            .frame(width: width)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.bottom, -DS.Space.gap / 2)
            .transition(.opacity)
    }

    /// Ad sorulacak mı: bir kez, tur bittikten sonra, yalnız Türkiye ve Arapça.
    private var shouldAskRoomName: Bool {
        guard !demoOnly, model.coachTourDone, !UserDefaults.standard.bool(forKey: Keys.roomNameAsked) else { return false }
        let env = ProcessInfo.processInfo.environment
        #if DEBUG
        if env["NINO_SCREENSHOT_ROOMASK"] != nil { return true }
        #endif
        if env["NINO_SCREENSHOT"] != nil { return false }
        return RoomSign.shouldAsk(region: Locale.current.region?.identifier,
                                  languages: Locale.preferredLanguages + [Loc.language])
    }

    private func askRoomNameIfNeeded() {
        if shouldAskRoomName { roomPrompt = true }
    }

    @ViewBuilder private var topCards: some View {
        VStack(spacing: DS.Space.gap) {
            if model.showsUpdateCard, let notice = model.updateState.notice {
                AppUpdateCard(notice: notice, unsupported: { if case .required = model.updateState { true } else { false } }())
                    .transition(.opacity)
            }
            if let offer = model.tvUpdateOffer {
                // TV'deki Nino eski: ana ekranın üstünde, renkli; tek tuşla kurulum (ilerleme % + MB).
                TVUpdateBanner(offer: offer, unsupported: model.tvBelowMinimum) { path.append(.tvUpdate) }
            }
        }
        .foregroundStyle(DS.Palette.text)
    }

    /// Sahnenin altındaki uyarılar ve kısa yollar.
    @ViewBuilder private var extras: some View {
        VStack(spacing: DS.Space.gap) {
            if phase == .notPaired && !model.isDemo {
                Button { model.startDemo() } label: {
                    Label { Text(L("demo.try")) } icon: { Image(systemName: "sparkles") }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(HomeStyle.text)
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .background(Capsule().fill(HomeStyle.glass))
                        .overlay(Capsule().strokeBorder(HomeStyle.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tryWithoutPS5")
            }
            if phase == .live && onPhone {
                HStack(spacing: 8) {
                    Image(systemName: "rotate.right").font(.system(size: 15, weight: .medium))
                    Text(L("home.rotate.hint")).font(.system(size: 14))
                }
                .foregroundStyle(HomeStyle.secondary)
                .frame(maxWidth: .infinity)
                .transition(.opacity)
            }
            if model.onDeviceStatus == .needsDownload && !demoOnly {
                LanguagePackCard().homeLightCard()
            }
            if model.onDeviceStatus == .unavailable && !model.onlineEngineActive {
                OldIOSCard { path.append(.settings) }.homeLightCard()
            } else if model.onDeviceStatus == .unsupported && !model.onlineEngineActive {
                NoteLine(text: L("translate.error.unsupportedlang"), color: HomeStyle.warning)
            }
            if !demoOnly, let game = model.libraryWarningGame {
                LibraryWarningCard(game: game) {
                    model.keyEntryRequested = true
                    path.append(contentsOf: [.settings, .translation])
                }
                .transition(.opacity)
            }
            if model.isRunning && !model.isDemo {
                if model.sessionLines == 0 && !model.isXbox {
                    NoteLine(text: L("psn.controller.warning"), color: HomeStyle.secondary)
                }
                Text(L("home.foreground.note"))
                    .font(DS.Font.caption)
                    .foregroundStyle(HomeStyle.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, DS.isPad ? 0 : 10)
    }

    /// Sol altta "Nino'ya Sor" robotu (Mac'teki yerinde); tur sürerken ve önizlemede yok.
    private var showsAssistant: Bool { !demoOnly && model.coachTourDone }

    @ViewBuilder private var assistant: some View {
        if showsAssistant {
            AskNinoButton()
                .padding(.leading, DS.Space.screen)
                .padding(.bottom, 10)
                .transition(.scale.combined(with: .opacity))
        }
    }

    /// Çeviri sürerken telefon yan çevrilince yatay altyazı ekranı açılır ("Bu telefon" ya da "İkisi de";
    /// TV'ye gidenin aynısı). Yalnız TV seçiliyse açılmaz.
    private var watchSideways: Bool { model.isDemo || (model.isRunning && model.settings.output.showsSideways) }

    /// Fiş balonunun anahtarı (Mac `hintKey`).
    private var hintKey: String {
        PlugHint.key(active: model.isDemo || model.isRunning || model.isStarting, canStart: model.canStart,
                     consolePaired: model.consolePaired, xbox: model.isXbox)
    }

    /// Sahnenin altı: solda tam ekran düğmesi (canlıyken); sağda, fişin hemen altında fiş balonu (telefonda; iPad'de
    /// balon sahnenin içinde, prizin üstündedir). Sahne gibi hep soldan sağa dizilir.
    private var underScene: some View {
        HStack(alignment: .top, spacing: 10) {
            if phase == .live {
                fullScreenButton.environment(\.layoutDirection, interfaceDirection)
            }
            Spacer(minLength: 0)
            if !DS.isPad {
                PlugHintBubble(text: L(hintKey), arrowUp: true, direction: interfaceDirection)
                    .padding(.trailing, 2)
                    .allowsHitTesting(false)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(minHeight: DS.isPad ? 0 : 36)
    }

    private var fullScreenButton: some View {
        Button { fullScreen = true } label: {
            Label(L("home.fullscreen"), systemImage: "arrow.up.left.and.arrow.down.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(HomeStyle.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(HomeStyle.glass))
                .overlay(Capsule().strokeBorder(HomeStyle.edge, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .transition(.opacity)
    }

    /// Fiş/priz: başlat ya da durdur; kurulum eksikse PS5 sayfası.
    private func toggle() {
        if model.isDemo { model.stopDemo(); return }
        Task {
            while model.isStarting { try? await Task.sleep(for: .milliseconds(50)) }
            if model.isRunning {
                model.stop()
            } else if model.canStart {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                await model.start()
            } else if !demoOnly {
                path.append(.ps5)
            }
        }
    }
}

/// PS5'siz önizleme: ana ekranın demo hâli.
struct DemoPreview: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []

    var body: some View {
        HomeScreen(path: $path, demoOnly: true, onClose: { dismiss() })
            .onAppear { model.startDemo() }
            .onDisappear { model.stopDemo() }
            // Koyu ana ekranda durum çubuğu açık renkli olsun.
            .preferredColorScheme(.dark)
    }
}

/// Telefon yan çevrilince tam ekran altyazıyı açar (ana ekran dikey kilitli olduğu için ivmeölçerle anlaşılır).
@MainActor
final class SidewaysWatcher: ObservableObject {
    private let motion = CMMotionManager()
    private var armed = false
    private var sidewaysSince: Date?

    func start(onSideways: @escaping () -> Void) {
        guard motion.isAccelerometerAvailable, !motion.isAccelerometerActive else { return }
        motion.accelerometerUpdateInterval = 0.1
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let a = data?.acceleration else { return }
            if a.y < -0.75 && abs(a.x) < 0.45 {
                self.armed = true
                self.sidewaysSince = nil
            } else if abs(a.x) > 0.75 && abs(a.y) < 0.45 {
                let since = self.sidewaysSince ?? Date()
                self.sidewaysSince = since
                if self.armed, Date().timeIntervalSince(since) >= 0.7, UIApplication.shared.applicationState == .active {
                    self.armed = false
                    onSideways()
                }
            }
        }
    }

    func stop() { motion.stopAccelerometerUpdates() }
    func disarm() { armed = false; sidewaysSince = nil }
}

/// iOS 26 öncesi: Apple'ın ücretsiz çevirisi yok.
/// Simge + başlık + açıklama + tek düğmeli vurgulu kart (TV güncellemesi, dil paketi).
struct ActionCard: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    let button: String
    var busy = false
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(title).font(.headline).foregroundStyle(DS.Palette.text) } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
            Text(detail).font(.subheadline).foregroundStyle(DS.Palette.secondary)
            Button(action: action) {
                HStack(spacing: 8) {
                    if busy { ProgressView().tint(.white) }
                    Text(button).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                }
                .padding(.horizontal, 14).padding(.vertical, 9).background(Capsule().fill(tint))
            }
            .buttonStyle(.plain)
            .disabled(busy)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(shape.fill(tint.opacity(0.08)))
        .overlay(shape.strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }
}

/// Apple çevirisinin dil paketi indirilmemiş (iOS 18+): "İndir" sistemin indirme penceresini açar (Translation
/// `prepareTranslation`); bitince durum yeniden okunur ve kart kaybolur. Tarif: ana-ekran.md §2.2.
private struct LanguagePackCard: View {
    @EnvironmentObject private var model: AppModel
    @State private var request = LanguagePackRequest()

    var body: some View {
        let target = Languages.normalized(model.settings.targetLanguage)
        // Kaynak dilin adı arayüz dilinde (telefonun sistem dilinde değil).
        let source = Loc.locale.localizedString(forLanguageCode: model.settings.sourceLanguage) ?? model.settings.sourceLanguage
        ActionCard(symbol: "arrow.down.circle", tint: DS.Palette.accent,
                   title: L("langpack.title", source, Languages.nativeName(target)),
                   detail: L("langpack.detail"), button: L("langpack.download"), busy: request.busy) {
            request.start(source: model.settings.sourceLanguage, target: target)
        }
        .modifier(LanguagePackDownload(request: $request) { await model.refreshTranslationStatus() })
    }
}

/// İndirme isteğinin durumu (test edilebilir): düğmeye basınca yapılandırma kurulur, iş bitince sıfırlanır.
struct LanguagePackRequest: Equatable {
    private(set) var source: String?
    private(set) var target: String?
    private(set) var attempt = 0
    var busy: Bool { source != nil }

    mutating func start(source: String, target: String) {
        guard !busy else { return }
        self.source = source
        self.target = target
        attempt += 1
    }

    mutating func finish() {
        source = nil
        target = nil
    }
}

private struct LanguagePackDownload: ViewModifier {
    @Binding var request: LanguagePackRequest
    let refresh: () async -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.modifier(LanguagePackTask(request: $request, refresh: refresh))
        } else {
            content
        }
    }
}

@available(iOS 18.0, *)
private struct LanguagePackTask: ViewModifier {
    @Binding var request: LanguagePackRequest
    let refresh: () async -> Void
    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .translationTask(configuration) { session in
                // Sistem indirme penceresini gösterir; kullanıcı vazgeçerse hata atar.
                try? await session.prepareTranslation()
                await refresh()
                request.finish()
            }
            .onChange(of: request.attempt) { _, _ in
                guard let source = request.source, let target = request.target else { return }
                let wanted = TranslationSession.Configuration(source: Locale.Language(identifier: source),
                                                               target: Locale.Language(identifier: target))
                if configuration?.source == wanted.source, configuration?.target == wanted.target {
                    configuration?.invalidate()
                } else {
                    configuration = wanted
                }
            }
    }
}

private struct OldIOSCard: View {
    @Environment(\.openURL) private var openURL
    let onAddKey: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(L("oldios.title")).font(.headline).foregroundStyle(DS.Palette.text) } icon: {
                Image(systemName: "info.circle.fill").foregroundStyle(DS.Palette.warning)
            }
            Text(L("oldios.body", UIDevice.current.systemVersion)).font(.subheadline).foregroundStyle(DS.Palette.secondary)
            ViewThatFits {
                HStack(spacing: 10) { buttons }
                VStack(alignment: .leading, spacing: 8) { buttons }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(shape.fill(DS.Palette.warning.opacity(0.08)))
        .overlay(shape.strokeBorder(DS.Palette.warning.opacity(0.35), lineWidth: 1))
    }

    @ViewBuilder private var buttons: some View {
        Button(action: onAddKey) {
            Label(L("oldios.add"), systemImage: "key.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 9).background(Capsule().fill(DS.Palette.accent))
        }
        .buttonStyle(.plain)
        Button { openURL(URL(string: "https://aistudio.google.com/apikey")!) } label: {
            Label(L("oldios.get"), systemImage: "arrow.up.right.square").font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.Palette.accent).padding(.vertical, 9)
        }
        .buttonStyle(.plain)
    }
}
