// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

// Ayarlar dışındaki koyu sayfaların ortak parçaları (Oyun Paketleri, Geçmiş, Nino'ya Sor, Sorunu Bildir): Mac'in koyu
// temasıyla aynı lacivert zemin, cam kartlar ve beyaz yazı. Renkler SettingsStyle'dan gelir.

extension View {
    /// Koyu sayfa görünüşü: lacivert zemin, beyaz yazı, mavi vurgu, açık renkli durum çubuğu. Sayfa (sheet) olarak
    /// açılanlarda sayfanın kendi zemini de koyudur; çağıran açık tema istese bile içerik koyu çizilir.
    func darkPageChrome() -> some View {
        font(SettingsStyle.row)
            .foregroundStyle(SettingsStyle.text)
            .tint(SettingsStyle.accent)
            .background(SettingsBackground())
            .environment(\.colorScheme, .dark)
            .preferredColorScheme(.dark)
            .presentationBackground { SettingsBackground() }
    }
}

/// İtilen koyu sayfa: üstte "‹ Geri" ve "Bitti", altında büyük başlık (yanında isteğe bağlı etiket), kayan içerik,
/// en altta sabit düğmeler.
struct DarkPage<Accessory: View, Content: View, Footer: View>: View {
    let title: String
    private let accessory: Accessory
    private let content: Content
    private let footer: Footer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closeSettings) private var closeSettings

    init(_ title: String,
         @ViewBuilder accessory: () -> Accessory,
         @ViewBuilder content: () -> Content,
         @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .readableColumn()
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.isPad ? 20 : 8)
                .padding(.bottom, 10)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(title)
                            .font(SettingsStyle.title)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                        accessory
                        Spacer(minLength: 0)
                    }
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .readableColumn()
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            DarkFooter { footer }
        }
        .toolbar(.hidden, for: .navigationBar)
        .darkPageChrome()
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.backward").font(.system(size: 16, weight: .semibold))
                    Text(L("common.back"))
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(SettingsStyle.accentText)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 8)
            Button(L("settings.done")) {
                if let closeSettings { closeSettings() } else { dismiss() }
            }
            .buttonStyle(SettingsButtonStyle(kind: .primary))
        }
        .frame(minHeight: 48)
    }
}

extension DarkPage where Accessory == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(title, accessory: { EmptyView() }, content: content, footer: footer)
    }
}

/// Sayfanın altındaki sabit düğme alanı (boşsa yer kaplamaz).
struct DarkFooter<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(spacing: DS.Space.gap) { content }
            .readableColumn()
            .padding(.horizontal, DS.Space.screen)
            .padding(.bottom, DS.isPad ? 40 : 16)
    }
}

/// Sayfa (sheet) başı: büyük başlık, sağ üstte yuvarlak cam kapatma düğmesi.
struct DarkSheetHeader: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(SettingsStyle.title)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            DarkRoundButton(symbol: "xmark", label: L("common.close.alt"), action: onClose)
        }
        .frame(minHeight: 48)
    }
}

/// Yuvarlak cam simge düğmesi (kapat, yeni sohbet).
struct DarkRoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(SettingsStyle.text)
                .frame(width: 38, height: 38)
                .background(Circle().fill(SettingsStyle.surface2))
                .overlay(Circle().strokeBorder(SettingsStyle.glassEdge, lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

/// Küçük koyu etiket ("Ücretsiz", "Kapalı").
struct DarkTag: View {
    let text: String
    var color: Color = SettingsStyle.secondary
    var fill: Color = SettingsStyle.surface2

    var body: some View {
        Text(text)
            .font(SettingsStyle.caption.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(SettingsStyle.border, lineWidth: 1))
    }
}

/// Kesikli kenarlı koyu bırakma alanı çizgisi (fotoğraf ekleme).
struct DarkDashedBorder: View {
    var cornerRadius: CGFloat = SettingsStyle.controlRadius

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(SettingsStyle.border, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .allowsHitTesting(false)
    }
}
