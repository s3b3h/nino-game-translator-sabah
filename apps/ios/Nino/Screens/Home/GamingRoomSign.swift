// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreText
import SwiftUI
import UIKit

/// TV'nin üstündeki neon oyun odası tabelası: eğik, dar ve kalın yazı, pembe → mor → mavi renk geçişi, pembe ve mavi
/// ışıma. Fiş takılıyken parlak, çıkıkken %35 soluk ve ışımasız (Mac ve tarif ile aynı).
struct GamingRoomSign: View {
    let name: String
    let lit: Bool
    /// TV'nin ekrandaki eni; yazı boyu buna göre (tarifte TV eninin ~%40'ı).
    let tvWidth: CGFloat
    @ObservedObject private var kufi = KufiFont.shared

    static let colors = [Color(rgb: 0xFF6AD5), Color(rgb: 0xC774FF), Color(rgb: 0x45C2FF)]

    private var arabic: Bool { RoomSign.isArabic(name) }
    private var text: String { RoomSign.text(for: name, turkish: Languages.isTurkish(Loc.language)) }

    /// Yazı boyu: TV eninin %6,5'i (DIN Condensed'te "YUNUS'S GAMING ROOM" eninin ~%45'i eder).
    static func fontSize(tvWidth: CGFloat) -> CGFloat { max(13, tvWidth * 0.065) }
    /// Tabelanın kapladığı yükseklik (ana ekran yer ayırırken kullanır).
    static func height(tvWidth: CGFloat) -> CGFloat { fontSize(tvWidth: tvWidth) * 1.35 }

    var body: some View {
        let size = Self.fontSize(tvWidth: tvWidth)
        let k = size / 78
        Text(verbatim: text)
            .font(font(size))
            .tracking(arabic ? 0 : 3 * k)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(LinearGradient(colors: Self.colors, startPoint: .leading, endPoint: .trailing))
            // DIN Condensed'in eğik hâli yok: Mac'teki italik görünüş için yazı eğilir (Arapçada eğilmez).
            .transformEffect(arabic ? .identity : CGAffineTransform(a: 1, b: 0, c: -0.2, d: 1, tx: size * 0.1, ty: 0))
            .environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
            .shadow(color: Color(red: 1, green: 90 / 255, blue: 210 / 255).opacity(lit ? 0.55 : 0), radius: 10 * k)
            .shadow(color: Color(red: 80 / 255, green: 170 / 255, blue: 1).opacity(lit ? 0.45 : 0), radius: 24 * k)
            .opacity(lit ? 1 : 0.35)
            .animation(.easeInOut(duration: 0.4), value: lit)
            .frame(maxWidth: tvWidth * 0.9)
            .frame(height: Self.height(tvWidth: tvWidth))
            .accessibilityLabel(Text(verbatim: text))
            .onAppear { if arabic { kufi.load() } }
            .onChange(of: name) { _, _ in if arabic { kufi.load() } }
    }

    private func font(_ size: CGFloat) -> Font {
        if arabic { return kufi.font(size: size) }
        return .custom("DINCondensed-Bold", fixedSize: size)
    }
}

/// Arapça tabela yazısı: Apple'ın Diwan Kufi yazı tipi (iOS'ta indirilerek gelir); gelene kadar ya da gelmezse kalın
/// Geeza Pro.
@MainActor
final class KufiFont: ObservableObject {
    static let shared = KufiFont()
    static let postScriptName = "DiwanKufi"
    @Published private(set) var available = UIFont(name: KufiFont.postScriptName, size: 12) != nil
    private var requested = false

    func font(size: CGFloat) -> Font {
        available ? .custom(Self.postScriptName, fixedSize: size) : .custom("GeezaPro-Bold", fixedSize: size)
    }

    func load() {
        guard !available, !requested else { return }
        requested = true
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: Self.postScriptName] as CFDictionary)
        CTFontDescriptorMatchFontDescriptorsWithProgressHandler([descriptor] as CFArray, nil) { state, _ in
            if state == .didFinish {
                Task { @MainActor in KufiFont.shared.available = UIFont(name: KufiFont.postScriptName, size: 12) != nil }
            }
            return true
        }
    }
}

/// "Oyun odanın adı ne olsun?": ilk kurulumda ve tabelalı sürüme güncelledikten sonraki ilk açılışta bir kez sorulur.
struct RoomNamePrompt: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @FocusState private var focused: Bool

    init(suggestion: String) { _name = State(initialValue: suggestion) }

    var body: some View {
        VStack(spacing: 22) {
            Text(L("room.prompt.title"))
                .font(SettingsStyle.title)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .padding(.top, 28)
            GamingRoomSign(name: name.isEmpty ? "NINO" : name, lit: !name.isEmpty, tvWidth: 300)
            TextField(L("room.name"), text: $name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focused)
                .onSubmit(save)
                .modifier(SettingsFieldBackground())
                .onChange(of: name) { _, new in
                    if new.count > RoomSign.maxNameLength { name = String(new.prefix(RoomSign.maxNameLength)) }
                }
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Button(L("common.save"), action: save)
                    .buttonStyle(SettingsButtonStyle(kind: .primary, fullWidth: true))
                    .disabled(RoomSign.cleaned(name).isEmpty)
                Button(L("common.skip"), action: skip)
                    .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, DS.Space.screen)
        .readableColumn()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .darkPageChrome()
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
        .onAppear { focused = true }
    }

    private func save() {
        let n = RoomSign.cleaned(name)
        guard !n.isEmpty else { return }
        model.settings.roomName = n
        model.settings.roomSign = true
        finish()
    }

    private func skip() {
        model.settings.roomSign = false
        finish()
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: Keys.roomNameAsked)
        dismiss()
    }
}

/// Ayarlar › Gösterim'deki tabela kartı: anahtar ve oda adı (değişiklik ana ekrana hemen yansır).
struct RoomSignSettingsCard: View {
    @EnvironmentObject private var model: AppModel
    @State private var name = ""

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: L("room.sign"), isOn: $model.settings.roomSign)
            if model.settings.roomSign {
                TextField(L("room.name"), text: $name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .modifier(SettingsFieldBackground())
                    .onChange(of: name) { _, new in
                        if new.count > RoomSign.maxNameLength { name = String(new.prefix(RoomSign.maxNameLength)); return }
                        model.settings.roomName = RoomSign.cleaned(new)
                    }
            }
        }
        .onAppear { name = model.settings.roomName }
    }
}
