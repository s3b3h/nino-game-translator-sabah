// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Ana ekrandan itilen sayfalar.
enum Route: Hashable {
    case settings, profile, connection, packs, target, platform, ps5, psn, about, history, tvInstall, tvUpdate
    // Ayarlar'ın bölümleri (Mac'teki Ayarlar sırasıyla).
    case passcode, appearance, translation, output, health, updates, reset
}

/// Uygulamanın kökü. Sıra: karşılama görülmediyse karşılama; kurulum bitmediyse kurulum adımı; değilse ana ekran.
/// Tarif: docs/yeni/ios/kurulum.md §2.
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var stack: [Route] = []
    #if DEBUG
    @State private var debugReport = false
    @State private var debugAsk = false
    #endif

    private enum Stage { case welcome, setup, home }

    private var stage: Stage {
        if !model.welcomeSeen { return .welcome }
        return model.step == .done ? .home : .setup
    }

    var body: some View {
        content
            // Kurulumda "Nino'ya Sor" robotu kurulum iskeletinin kendisinde (alt düğmelerin üstünde, kendi satırında).
            .environment(\.setupAssistant, stage != .home)
            .background(AppBackdrop())
            .font(DS.Font.body)
            .foregroundStyle(DS.Palette.text)
            // Tüm ekranlar Mac gibi koyu lacivert: durum çubuğu her yerde açık renkli.
            .preferredColorScheme(.dark)
            .tint(DS.Palette.accent)
            .environment(\.locale, Loc.locale)
            .environment(\.layoutDirection, Languages.direction(for: model.settings.targetLanguage))
            .id(model.settings.targetLanguage)
    }

    @ViewBuilder private var content: some View {
        switch stage {
        case .welcome:
            WelcomeScreen(target: $model.settings.targetLanguage, onFinish: model.finishWelcome)
        case .setup:
            setupScreen
        case .home:
            NavigationStack(path: $stack) {
                HomeScreen(path: $stack).navigationDestination(for: Route.self, destination: page)
            }
            .environment(\.closeSettings, { stack = [] })
            #if DEBUG
            // Ekran karşılaştırması: NINO_SCREENSHOT_ROUTE=tvinstall ile TV kurulumu ekranı doğrudan açılır.
            .onAppear {
                switch ProcessInfo.processInfo.environment["NINO_SCREENSHOT_ROUTE"] {
                case "tvinstall": stack = [.tvInstall]
                case "settings": stack = [.settings]
                case "about": stack = [.settings, .about]
                case "connection": stack = [.settings, .connection]
                case "appearance": stack = [.settings, .appearance]
                case "translation": stack = [.settings, .translation]
                case "output": stack = [.settings, .output]
                case "health": stack = [.settings, .health]
                case "updates": stack = [.settings, .updates]
                case "passcode": stack = [.settings, .passcode]
                case "reset": stack = [.settings, .reset]
                case "report": debugReport = true
                case "packs": stack = [.settings, .translation, .packs]
                case "history": stack = [.history]
                case "ask": debugAsk = true
                default: break
                }
            }
            .sheet(isPresented: $debugReport) { ReportProblemSheet().withAppModel() }
            .sheet(isPresented: $debugAsk) { AskNinoSheet().preferredColorScheme(.dark).withAppModel() }
            #endif
            .overlayPreferenceValue(TourAnchorKey.self) { anchors in
                if showsTour { CoachTour(anchors: anchors) { withAnimation { model.coachTourDone = true } } }
            }
        }
    }

    private var showsTour: Bool { !model.coachTourDone && stack.isEmpty && !model.isRunning }

    // MARK: Kurulum

    @ViewBuilder private var setupScreen: some View {
        let xbox = model.isXbox
        if model.step <= .psnLogin {
            if !model.platformChosen {
                PlatformScreen(onBack: { model.welcomeSeen = false }, onDone: {})
            } else if xbox {
                XboxLoginScreen(onBack: unchoosePlatform, onSkip: model.skipSetup, onDone: leaveSignIn)
            } else {
                PSNScreen(onBack: unchoosePlatform, onSkip: model.skipSetup, onDone: leaveSignIn)
            }
        } else if model.step == .console {
            if xbox {
                XboxConsoleScreen(onBack: model.back, onSkip: model.skipSetup, onSignIn: model.back, onDone: model.advance)
            } else {
                PairScreen(onBack: model.back, onSkip: model.skipSetup, onDone: model.advance)
            }
        } else {
            TargetScreen(onBack: model.back, onDone: model.advance)
        }
    }

    private func unchoosePlatform() { model.platformChosen = false }

    /// Girişten sonra: karşılama adımındaysak önce giriş adımına, sonra konsol adımına geçilir.
    private func leaveSignIn() {
        if model.step == .welcome { model.advance() }
        model.advance()
    }

    // MARK: Alt sayfalar

    private func pop() { _ = stack.popLast() }

    /// Bir sayfayı kapatıp yerine başkasını açar (ör. önce giriş, ardından eşleme).
    private func replaceTop(with route: Route) {
        pop()
        stack.append(route)
    }

    @ViewBuilder private func page(_ route: Route) -> some View {
        switch route {
        case .settings: SettingsScreen(path: $stack)
        // Profil ayrı sayfa değil (Mac'te yok): içindekiler Ayarlar bölümlerinde; eski girişler Ayarlar'ı açar.
        case .profile: SettingsScreen(path: $stack)
        case .connection: ConnectionScreen(path: $stack)
        case .packs: PacksScreen()
        case .about: AboutScreen()
        case .history: HistoryScreen()
        case .psn: PSNScreen(onBack: pop, onDone: pop)
        case .target: TargetScreen(setup: false, onBack: pop, onDone: pop)
        case .tvInstall: TVInstallScreen(onDone: { stack = [] })
        case .tvUpdate: TVInstallScreen(update: true, onDone: { stack = [] })
        case .passcode: PasscodeSettingsScreen()
        case .appearance: AppearanceSettingsScreen()
        case .translation: TranslationSettingsScreen(path: $stack)
        case .output: OutputSettingsScreen(path: $stack)
        case .health: HealthSettingsScreen()
        case .updates: UpdatesSettingsScreen()
        case .reset: ResetSettingsScreen()
        case .platform:
            PlatformScreen(onBack: pop) {
                pop()
                let xboxIncomplete = !model.xboxSignedIn || model.xboxConsole == nil
                if model.isXbox && xboxIncomplete { stack.append(.ps5) }
            }
        case .ps5:
            consolePage
        }
    }

    /// "PS5 ve bağlantı": giriş eksikse önce giriş, sonra eşleme ya da Xbox seçimi.
    @ViewBuilder private var consolePage: some View {
        if model.isXbox {
            if model.xboxSignedIn {
                XboxConsoleScreen(onBack: pop, onSignIn: model.xboxSignOut, onDone: pop)
            } else {
                XboxLoginScreen(onBack: pop, onDone: { replaceTop(with: .ps5) })
            }
        } else if model.accountID == nil {
            PSNScreen(onBack: pop, onDone: { replaceTop(with: .ps5) })
        } else {
            PairScreen(onBack: pop, onDone: pop)
        }
    }
}
