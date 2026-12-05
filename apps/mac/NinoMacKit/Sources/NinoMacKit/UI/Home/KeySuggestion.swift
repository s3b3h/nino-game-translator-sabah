// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI
#if canImport(Translation)
import Translation
#endif

/// Ana ekranın anahtarsız çeviri önerileri (TranslationNudges.swift):
/// - kütüphanede olmayan bir oyun tanındı ve çevrimiçi anahtar yok: küçük, kapatılabilir "Bu oyun kütüphanede yok"
///   uyarısı (kütüphanedeki oyunlar ücretsiz; diğerleri için API anahtarı önerilir). Tıklayınca Ayarlar › Çeviri,
///   API anahtarları kartına kaydırılmış ve Gemini satırı açık gelir; kapatılınca o oyunda bir daha çıkmaz.
///   Anahtarsız çeviri (cihaz + havuz) yine sürer; bu yalnız bir uyarıdır,
/// - cihaz içi çevirinin dil paketi eksik: bir kez indirme önerisi (Sistem Ayarları › Genel › Dil ve Bölge ›
///   Çeviri Dilleri). macOS 26'da bunun yerine Apple'ın kendi indirme penceresi açılır (cihaz çevirisi hemen
///   kullanılabilsin). Kalıcı "dil paketi" uyarı kartı ayrıca yerinde kalır.
struct HomeKeySuggestion: View {
    let state: AppState
    @Environment(\.locale) private var locale

    static let languageSettings = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension")!

    var body: some View {
        Group {
            if let game = state.keySuggestionGame {
                card(game)
                    .padding(.horizontal, NinoSpacing.xl)
                    .padding(.top, 6)
                    .transition(.opacity)
            }
        }
    }

    private func card(_ game: RecognizedGame) -> some View {
        HStack(spacing: 10) {
            Button {
                state.open(.settingsAPIKeys)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(NinoColor.warning)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(HomeText.string("home.keySuggestion.title", locale))
                            .font(.nino(.callout).weight(.semibold))
                            .foregroundStyle(NinoColor.accentText)
                        Text(HomeText.string("home.keySuggestion.detail %@", locale, game.name))
                            .font(.nino(.caption))
                            .foregroundStyle(NinoColor.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                state.nudges.dismissKeySuggestion(gameID: game.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(NinoColor.textSecondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(HomeText.string("home.keySuggestion.dismiss", locale))
            .accessibilityLabel(HomeText.string("home.keySuggestion.dismiss", locale))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: 520)
        .ninoGlass(cornerRadius: NinoRadius.card, edge: false)
    }
}

/// Cihaz çevirisinin dil paketini Apple'ın kendi penceresiyle indirtir (macOS 26+; öncesinde bir şey yapmaz).
/// İndirme bitince çevirmen hazırlığı yeniden okunur; cihaz çevirisi bir sonraki satırda kullanılır.
struct LanguagePackDownload: ViewModifier {
    let state: AppState
    let request: Int
    var onFinished: () -> Void = {}

    static var isAvailable: Bool {
        #if canImport(Translation)
        if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }

    func body(content: Content) -> some View {
        #if canImport(Translation)
        if #available(macOS 26.0, *) {
            content.modifier(LanguagePackDownload26(state: state, request: request, onFinished: onFinished))
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if canImport(Translation)
@available(macOS 26.0, *)
private struct LanguagePackDownload26: ViewModifier {
    let state: AppState
    let request: Int
    let onFinished: () -> Void
    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .translationTask(configuration) { session in
                try? await session.prepareTranslation()
                let s = state.settings
                let readiness = await TranslatorReadinessCheck.current(source: s.sourceLanguage, target: s.targetLanguage)
                await MainActor.run {
                    state.translator = readiness
                    onFinished()
                }
            }
            .onChange(of: request) { _, _ in
                let s = state.settings
                let wanted = TranslationSession.Configuration(source: Locale.Language(identifier: s.sourceLanguage),
                                                              target: Locale.Language(identifier: s.targetLanguage))
                if configuration?.source == wanted.source, configuration?.target == wanted.target {
                    configuration?.invalidate()
                } else {
                    configuration = wanted
                }
            }
    }
}
#endif

/// Dil paketi önerisi ana ekranın kökünde durur (öneri kartı yokken boş kalan görünüme bağlıyken hiç çalışmıyordu):
/// macOS 26'da Apple'ın indirme penceresi, öncesinde "Sistem Ayarlarına git" uyarısı; ikisi de bir kez.
struct LanguagePackOffer: ViewModifier {
    let state: AppState
    @Environment(\.locale) private var locale
    @Environment(\.ninoStaticRendering) private var isStatic
    @State private var packOfferShown = false
    @State private var downloadRequest = 0

    func body(content: Content) -> some View {
        content
            .modifier(LanguagePackDownload(state: state, request: downloadRequest,
                                           onFinished: { state.nudges.markLanguagePackDownloadAsked() }))
            .onAppear(perform: considerPackOffer)
            .onChange(of: state.offersLanguagePack) { _, _ in considerPackOffer() }
            .alert(HomeText.string("home.packOffer.title", locale), isPresented: $packOfferShown) {
                Button(HomeText.string("home.packOffer.open", locale)) {
                    NSWorkspace.shared.open(HomeKeySuggestion.languageSettings)
                }
                Button(HomeText.string("home.packOffer.later", locale), role: .cancel) {}
            } message: {
                Text(HomeText.string("home.packOffer.message %@ %@", locale,
                                     HomeStatus.languageName(state.settings.sourceLanguage, locale),
                                     HomeStatus.languageName(state.settings.targetLanguage, locale)))
            }
    }

    private func considerPackOffer() {
        guard !isStatic, state.offersLanguagePack, !packOfferShown else { return }
        if LanguagePackDownload.isAvailable {
            // Bir kez sayılması Apple'ın penceresi kapandıktan sonra (`onFinished`); açılmadıysa sonra yine denenir.
            downloadRequest += 1
        } else {
            state.nudges.markLanguagePackOffered()
            packOfferShown = true
        }
    }
}
