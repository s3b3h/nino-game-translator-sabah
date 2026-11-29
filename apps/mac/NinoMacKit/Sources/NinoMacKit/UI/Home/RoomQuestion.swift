// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI

// "Oyun odanın adı ne olsun?": ilk kurulumdan sonra ve bu özelliği getiren sürüme geçince ana ekranda bir kez sorulur
// (yalnız bölge Türkiye/Arap ülkesi ya da dil Arapçaysa). Kaydet tabelayı açar; Atla ya da Esc yalnız "soruldu" yazar.

/// Sorunun karar verirken baktığı sistem bilgileri (testlerde elle verilir).
public struct RoomQuestionContext: Sendable {
    public var regionCode: String?
    public var systemLanguages: [String]
    public var fullUserName: String
    public var shortUserName: String

    public init(regionCode: String?, systemLanguages: [String], fullUserName: String, shortUserName: String = "") {
        self.regionCode = regionCode
        self.systemLanguages = systemLanguages
        self.fullUserName = fullUserName
        self.shortUserName = shortUserName
    }

    public static var current: RoomQuestionContext {
        RoomQuestionContext(regionCode: Locale.current.region?.identifier,
                            systemLanguages: Locale.preferredLanguages,
                            fullUserName: NSFullUserName(), shortUserName: NSUserName())
    }
}

public extension HomeUIState {
    /// Ana ekran göründüğünde çağrılır: kurallar uyuyorsa soruyu açar (ad alanı hesap adının ilk sözcüğüyle dolu).
    /// Bayrak yeri yoksa (`hintDefaults` nil: testler, önizlemeler) hiç sormaz.
    func considerRoomQuestion(_ state: AppState, context: RoomQuestionContext = .current) {
        guard let defaults = hintDefaults, !roomQuestionOpen, splashFinished, state.isSetupComplete,
              state.activeSheet == nil else { return }
        let interface = MainWindowView.interfaceLanguage(for: state.settings.targetLanguage)
        guard RoomSign.shouldAsk(asked: defaults.bool(forKey: RoomSign.askedKey), signOn: state.settings.roomSign,
                                 regionCode: context.regionCode, systemLanguages: context.systemLanguages,
                                 interfaceLanguage: interface) else { return }
        let saved = RoomSign.clean(state.settings.roomName)
        showRoomQuestion(draft: saved.isEmpty
                         ? RoomSign.defaultName(fullUserName: context.fullUserName, shortUserName: context.shortUserName)
                         : saved)
    }

    /// Soruyu verilen adla açar (ekran görüntüleri de bunu kullanır).
    func showRoomQuestion(draft: String) {
        roomQuestionDraft = RoomSign.limit(draft)
        roomQuestionOpen = true
    }

    /// Kaydet: ad yazılır, tabela açılır.
    func saveRoomQuestion(_ state: AppState) {
        let name = RoomSign.clean(roomQuestionDraft)
        guard !name.isEmpty else { return }
        state.settings.roomName = name
        state.settings.roomSign = true
        finishRoomQuestion()
    }

    /// Atla (ve Esc): tabela kapalı kalır; Ayarlar › Ana ekran'dan sonradan açılabilir.
    func skipRoomQuestion() {
        finishRoomQuestion()
    }

    private func finishRoomQuestion() {
        hintDefaults?.set(true, forKey: RoomSign.askedKey)
        roomQuestionOpen = false
    }
}

/// Soru kartı: pencerenin üstünde soluk zemin ve küçük kart (kurulumdan çıkış sorusuyla aynı biçim; ekran görüntüsünde
/// de çizilir). Altta tabelanın küçük önizlemesi yazdıkça değişir.
struct RoomQuestionView: View {
    let state: AppState
    let ui: HomeUIState
    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale

    private var canSave: Bool { !RoomSign.clean(ui.roomQuestionDraft).isEmpty }

    var body: some View {
        ZStack {
            Color.black.opacity(scheme == .dark ? 0.45 : 0.25)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .accessibilityHidden(true)
            VStack(spacing: NinoSpacing.l) {
                Image(systemName: "sparkles.tv")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(NinoColor.accentText)
                    .accessibilityHidden(true)
                HText("home.room.question")
                    .font(.nino(.title))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                RoomNameField(text: Binding(get: { ui.roomQuestionDraft },
                                            set: { ui.roomQuestionDraft = RoomSign.limit($0) }),
                              placeholder: SettingsText.string("settings.room.name", locale)) {
                    if canSave { ui.saveRoomQuestion(state) }
                }
                RoomSignPreview(name: ui.roomQuestionDraft)
                HStack(spacing: NinoSpacing.m) {
                    Button { ui.skipRoomQuestion() } label: {
                        HText("home.room.skip").frame(minWidth: 110 - 2 * NinoSpacing.l)
                    }
                    .buttonStyle(.nino(.secondary, size: .large))
                    Button { ui.saveRoomQuestion(state) } label: {
                        NinoText("settings.passcode.save", table: SettingsText.table, arguments: [])
                            .frame(minWidth: 110 - 2 * NinoSpacing.l)
                    }
                    .buttonStyle(.nino(.primary, size: .large))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
                }
                .padding(.top, NinoSpacing.s)
            }
            .padding(NinoSpacing.xxl)
            .frame(maxWidth: 440)
            .background(NinoRadius.shape(NinoRadius.card).fill(NinoColor.background))
            .overlay(NinoRadius.shape(NinoRadius.card).strokeBorder(NinoColor.glassEdge, lineWidth: 1))
            .clipShape(NinoRadius.shape(NinoRadius.card))
            .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}

/// Oda adı alanı (en çok 16 karakter); ekran görüntüsünde düz kutu.
struct RoomNameField: View {
    @Binding var text: String
    let placeholder: String
    var onSubmit: () -> Void = {}
    @Environment(\.ninoStaticRendering) private var isStatic

    var body: some View {
        if isStatic {
            Text(text.isEmpty ? placeholder : text)
                .foregroundStyle(text.isEmpty ? NinoColor.textSecondary : NinoColor.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, NinoSpacing.l)
                .frame(minHeight: 44)
                .ninoGlass(cornerRadius: NinoRadius.control)
        } else {
            TextField(placeholder, text: $text)
                .onSubmit(onSubmit)
                .ninoTextField()
        }
    }
}

/// Tabelanın küçük önizlemesi: koyu zemin üstünde, yanık hâlde.
struct RoomSignPreview: View {
    let name: String
    @Environment(\.locale) private var locale

    var body: some View {
        let box = CGRect(x: 0, y: 0, width: 300, height: 40)
        ZStack {
            RoundedRectangle(cornerRadius: NinoRadius.inner + 2, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.04, green: 0.08, blue: 0.20),
                                              Color(red: 0.03, green: 0.04, blue: 0.10)],
                                     startPoint: .top, endPoint: .bottom))
            if let content = RoomSign.text(name: name, uppercaseLanguage: NinoL10n.languageCode(for: locale)) {
                RoomSignView(content: content, lit: true, box: box, tvWidth: 560)
                    .frame(width: box.width, height: box.height, alignment: .topLeading)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .frame(height: 64)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
