// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

// Kurulum sayfalarının koyu görünüşü (Mac'teki kurulum sihirbazının telefon hâli): Ayarlar'la aynı lacivert
// degrade zemin, yarı saydam cam kartlar, beyaz yazı ve mavi ana düğme. Renkler SettingsStyle'dan gelir; buradaki
// parçalar genel tasarım parçalarının (NinoScreen, Tile, HeroTitle…) koyu karşılıklarıdır.

// MARK: Sayfa iskeleti

extension EnvironmentValues {
    /// Kurulumda (karşılama ve kurulum adımları) "Nino'ya Sor" robotu gösterilir; ayarlardan açılan TV kurulumunda yok.
    @Entry var setupAssistant = false
}

/// Kurulum ekranlarının üç bölmeli iskeleti (üst satır, kayan içerik, altta sabit düğmeler); koyu zemin ve beyaz
/// durum çubuğu.
struct SetupScreen<Header: View, Content: View, Footer: View>: View {
    private let header: Header
    private let content: Content
    private let footer: Footer
    @Environment(\.setupAssistant) private var assistant

    init(@ViewBuilder header: () -> Header,
         @ViewBuilder content: () -> Content,
         @ViewBuilder footer: () -> Footer) {
        self.header = header()
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .readableColumn()
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.isPad ? 20 : 8)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: DS.Space.gap) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .readableColumn()
                    .padding(.horizontal, DS.Space.screen)
                    .padding(.top, DS.Space.gap)
                    .padding(.bottom, DS.Space.screen)
            }
            VStack(spacing: DS.Space.gap) {
                // Robot alt düğmelerin üstünde kendi satırında: üstte yüzerken alttaki bağlantıların üstüne biniyordu
                // ("İkinci Hesap Ne…", "PS5 Olmadan D…").
                if assistant {
                    HStack {
                        Spacer(minLength: 0)
                        AskNinoButton(compact: true)
                    }
                }
                footer
            }
                .readableColumn()
                .padding(.horizontal, DS.Space.screen)
                .padding(.bottom, DS.isPad ? 40 : 20)
        }
        .setupDark()
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension SetupScreen where Footer == EmptyView {
    init(@ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.init(header: header, content: content, footer: { EmptyView() })
    }
}

extension View {
    /// Koyu zemin, beyaz yazı, mavi vurgu ve koyu renk düzeni (klavye, menü, durum çubuğu).
    func setupDark() -> some View {
        font(DS.Font.body)
            .foregroundStyle(SettingsStyle.text)
            .tint(SettingsStyle.accent)
            .background(SettingsBackground())
            .environment(\.colorScheme, .dark)
            .preferredColorScheme(.dark)
    }
}

// MARK: Başlıklar

/// Büyük başlık: isteğe bağlı adım satırı, başlık, açıklama.
struct SetupTitle: View {
    var step: String? = nil
    let title: String
    var lead: String? = nil
    var spacing: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            if let step {
                Text(step).font(DS.Font.step).foregroundStyle(SettingsStyle.accentText)
            }
            Text(title)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .tracking(-0.3)
                .foregroundStyle(SettingsStyle.text)
                .fixedSize(horizontal: false, vertical: true)
            if let lead {
                Text(lead)
                    .font(DS.Font.heroLead)
                    .foregroundStyle(SettingsStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, spacing == 4 ? 2 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Alt sayfaların üst satırı: geri düğmesi, başlık.
struct SetupBackHeader: View {
    let title: String
    let onBack: () -> Void

    init(_ title: String, onBack: @escaping () -> Void) {
        self.title = title
        self.onBack = onBack
    }

    var body: some View {
        HStack(spacing: DS.Space.gap) {
            SetupIconButton(symbol: "chevron.backward", label: L("common.back"), action: onBack)
            Text(title).font(DS.Font.title).lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .frame(height: DS.Size.icon)
    }
}

/// 44×44 koyu cam kare simge düğmesi.
struct SetupIconButton: View {
    let symbol: String
    let label: String
    var tint: Color = SettingsStyle.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: DS.Size.icon, height: DS.Size.icon)
                .settingsGlass(cornerRadius: SettingsStyle.controlRadius)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

// MARK: Kartlar

/// Koyu cam kart; seçiliyken mavi kenar.
struct SetupCard<Content: View>: View {
    var selected = false
    var spacing: CGFloat = 8
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsStyle.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: spacing, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.tile)
            .settingsGlass()
            .overlay {
                if selected {
                    shape.strokeBorder(SettingsStyle.accent, lineWidth: 1.5)
                        .shadow(color: SettingsStyle.accent.opacity(0.35), radius: 8)
                        .allowsHitTesting(false)
                }
            }
    }
}

/// Örnek ve tanıtım içeriği için büyük cam sahne (Mac'teki kurulum kartı).
struct SetupStage<Content: View>: View {
    var height: CGFloat? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack(content: content)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .settingsGlass(cornerRadius: DS.Radius.stage)
            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
    }
}

/// Başlık ve açıklamalı küçük kart; başlığın önünde renkli simge.
struct SetupInfoCard: View {
    let symbol: String
    let title: String
    let detail: String
    var selected = false

    var body: some View {
        SetupCard(selected: selected) {
            // Simge üstte: yan yana iken dar kartta (SE) başlığa yer kalmıyor, sözcük ortadan bölünüyordu
            // ("göremiyoru m"). Uzun sözcük sığmazsa yazı biraz küçülür.
            SetupSymbol(symbol: symbol, color: selected ? SettingsStyle.accentText : SettingsStyle.secondary)
            Text(title).font(DS.Font.headline)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail).font(DS.Font.caption).foregroundStyle(SettingsStyle.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Kart içindeki kutusuz simge.
struct SetupSymbol: View {
    let symbol: String
    var color: Color = SettingsStyle.secondary

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }
}

/// Kart içindeki satır ayracı.
struct SetupDivider: View {
    var body: some View {
        Rectangle().fill(SettingsStyle.border.opacity(0.6)).frame(height: 1)
    }
}

// MARK: Etiketler ve durum

/// Durum satırı ("● Hazır").
struct SetupStatus: View {
    let text: String
    var dotColor: Color? = nil

    var body: some View {
        HStack(spacing: DS.Space.inline) {
            if let dotColor { StatusDot(color: dotColor) }
            Text(text).font(DS.Font.caption.monospacedDigit()).lineLimit(1)
        }
        .foregroundStyle(SettingsStyle.text)
    }
}

/// Küçük etiket ("Beta", "Kurulu değil").
struct SetupTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(DS.Font.caption.monospacedDigit())
            .lineLimit(1)
            .foregroundStyle(SettingsStyle.secondary)
            .padding(.horizontal, 8)
            .frame(height: DS.Size.tag)
            .background(RoundedRectangle(cornerRadius: DS.Radius.tag).fill(SettingsStyle.surface2))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.tag).strokeBorder(SettingsStyle.border, lineWidth: 1))
    }
}

/// Uyarı satırı (varsayılan turuncu).
struct SetupNote: View {
    let text: String
    var color: Color = SettingsStyle.warning

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
        }
        .font(DS.Font.caption)
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Karşılama sayfa noktaları.
struct SetupDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? SettingsStyle.accent : SettingsStyle.text.opacity(0.22))
                    .frame(width: i == current ? 22 : 8, height: 8)
            }
        }
        .animation(.easeOut(duration: 0.2), value: current)
        .accessibilityHidden(true)
    }
}

// MARK: Düğmeler ve alanlar

/// Kurulum düğmeleri: birincil (mavi degrade, tam genişlik), ikincil (cam), sade (mavi yazı), tehlikeli (kırmızı).
struct SetupButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, ghost, danger }
    var kind: Kind = .primary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return configuration.label
            .font(DS.Font.headline)
            .lineLimit(1)
            .padding(.horizontal, kind == .ghost ? 12 : 20)
            .frame(maxWidth: kind == .ghost ? nil : .infinity)
            .frame(minHeight: kind == .ghost ? DS.Size.smallButton : 54)
            .foregroundStyle(foreground)
            .background {
                switch kind {
                case .primary:
                    shape.fill(LinearGradient(colors: [pressed ? SettingsStyle.accentHi : SettingsStyle.accent, SettingsStyle.deepNavy],
                                              startPoint: .top, endPoint: .bottom))
                        .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                        .shadow(color: SettingsStyle.accent.opacity(isEnabled && !pressed ? 0.40 : 0.12), radius: 14, y: 4)
                case .secondary:
                    shape.fill(SettingsStyle.glassFill)
                        .overlay(shape.strokeBorder(SettingsStyle.glassEdge, lineWidth: 1))
                case .ghost:
                    Color.clear
                case .danger:
                    shape.fill(SettingsStyle.dangerSoft)
                        .overlay(shape.strokeBorder(SettingsStyle.danger.opacity(0.35), lineWidth: 1))
                }
            }
            .contentShape(shape)
            .scaleEffect(pressed ? 0.97 : 1)
            .opacity(isEnabled ? (pressed ? 0.9 : 1) : 0.4)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary: .white
        case .secondary: SettingsStyle.text
        case .ghost: SettingsStyle.accentText
        case .danger: SettingsStyle.danger
        }
    }
}

extension ButtonStyle where Self == SetupButtonStyle {
    static var setupPrimary: SetupButtonStyle { SetupButtonStyle(kind: .primary) }
    static var setupSecondary: SetupButtonStyle { SetupButtonStyle(kind: .secondary) }
    static var setupGhost: SetupButtonStyle { SetupButtonStyle(kind: .ghost) }
    static var setupDanger: SetupButtonStyle { SetupButtonStyle(kind: .danger) }
}

/// Alttaki iki yazı bağlantısı: sığarsa yan yana (iki uçta), sığmazsa alt alta ortada. Kesilmezler
/// (önceden dar telefonda "İkinci Hesap Ne…", "PS5 Olmadan D…" oluyordu).
struct SetupLinkRow<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                leading().fixedSize()
                Spacer(minLength: 0)
                trailing().fixedSize()
            }
            VStack(spacing: 4) {
                leading().fixedSize()
                trailing().fixedSize()
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// "PS5'siz Deneyin" (koyu zemin için).
struct SetupTryButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label { Text(L("demo.try")) } icon: { Image(systemName: "sparkles") }
        }
        .buttonStyle(.setupGhost)
        .layoutPriority(1)
        .accessibilityIdentifier("tryWithoutPS5")
    }
}

/// Koyu giriş alanı.
struct SetupFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        SetupFieldBox { configuration }
    }
}

/// Alan kutusu. Yazı satırı kutudan ince olduğundan kutunun her yerine dokununca alan odaklanır
/// (yoksa yalnız ortadaki satıra dokununca klavye açılıyordu; Tolga, LG passphrase).
struct SetupFieldBox<Field: View>: View {
    @ViewBuilder let field: () -> Field
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsStyle.controlRadius, style: .continuous)
        field()
            .focused($focused)
            .font(.system(size: 17))
            .foregroundStyle(SettingsStyle.text)
            .padding(.horizontal, DS.Space.tile)
            .frame(maxWidth: .infinity, minHeight: DS.Size.field, alignment: .leading)
            .background(shape.fill(SettingsStyle.surface2))
            .overlay(shape.strokeBorder(SettingsStyle.border, lineWidth: 1))
            .contentShape(shape)
            .onTapGesture { focused = true }
    }
}
