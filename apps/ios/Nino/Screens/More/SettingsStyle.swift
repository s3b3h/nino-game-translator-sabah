// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

// Ayarlar'ın koyu görünüşü (Mac'teki Ayarlar penceresinin telefon hâli): lacivert degrade zemin, büyük başlık,
// sağ üstte "Bitti", renkli simgeli satırlar ve yarı saydam kartlar. Renkler yalnız Ayarlar'a özeldir; genel
// palet (DS.Palette) açık temada kalır. Değerler Mac'in koyu temasından (NinoColors, NinoSurfaces) alındı.

enum SettingsStyle {
    static let bgTop = Color(red: 0.02, green: 0.04, blue: 0.10)
    static let bgBottom = Color(red: 0.04, green: 0.09, blue: 0.22)
    static let glow = Color(red: 0.00, green: 0.44, blue: 0.82)
    static let glowDeep = Color(red: 0.00, green: 0.13, blue: 0.36)

    static let text = Color(rgb: 0xF2F5FB)
    static let secondary = Color(rgb: 0x9DA9C6)
    static let accent = Color(rgb: 0x2D8CFF)
    static let accentHi = Color(rgb: 0x5AA6FF)
    static let accentText = Color(rgb: 0x7DB8FF)
    static let deepNavy = Color(red: 0.0, green: 0.19, blue: 0.52)
    static let surface2 = Color(rgb: 0x16224A)
    static let border = Color(rgb: 0x2A3A68)
    static let success = Color(rgb: 0x5FD39A)
    static let warning = Color(rgb: 0xF5AE62)
    static let danger = Color(rgb: 0xFF8A80)
    static let dangerSoft = Color(rgb: 0x3A1E24)

    /// Cam kartın altına serilen renk ve 1 pt kenarı.
    static let glassFill = Color(red: 0.06, green: 0.10, blue: 0.22).opacity(0.55)
    static let glassEdge = Color.white.opacity(0.12)

    static let cardRadius: CGFloat = 22
    static let controlRadius: CGFloat = 14
    static let rowHeight: CGFloat = 52

    static let title = Font.system(size: 28, weight: .bold, design: .rounded)
    static let row = Font.system(size: 16)
    static let headline = Font.system(size: 16, weight: .semibold)
    static let caption = Font.system(size: 13)
}

/// Ayarlar listesindeki bölümler: başlık, simge, renk (Mac'teki SettingsSection ile aynı sıra ve renkler).
/// OBS yerine telefonda "Gösterim" (altyazı TV'de mi, telefonda mı) durur.
enum SettingsItem: String, CaseIterable, Identifiable {
    case connection, passcode, appearance, translation, output, health, updates, askNino, report, about, reset

    var id: String { rawValue }

    static let groups: [[SettingsItem]] = [
        [.connection, .passcode],
        [.appearance, .translation],
        [.output],
        [.health, .updates, .askNino, .report, .about],
        [.reset],
    ]

    var title: String {
        switch self {
        case .output: L("home.output")
        default: L("settings.section.\(rawValue)")
        }
    }

    var symbol: String {
        switch self {
        case .connection: "cable.connector"
        case .passcode: "lock"
        case .appearance: "captions.bubble"
        case .translation: "globe"
        case .output: "tv"
        case .health: "waveform.path.ecg"
        case .updates: "arrow.down.circle"
        case .askNino: "bubble.left.and.text.bubble.right"
        case .report: "exclamationmark.bubble"
        case .about: "info.circle"
        case .reset: "arrow.counterclockwise"
        }
    }

    var color: Color {
        switch self {
        case .connection: Color(red: 0.10, green: 0.45, blue: 0.95)
        case .passcode: Color(red: 0.30, green: 0.35, blue: 0.45)
        case .appearance: Color(red: 0.00, green: 0.44, blue: 0.82)
        case .translation: Color(red: 0.00, green: 0.62, blue: 0.75)
        case .output: Color(red: 0.92, green: 0.26, blue: 0.30)
        case .health: Color(red: 0.95, green: 0.30, blue: 0.45)
        case .updates: Color(red: 0.12, green: 0.62, blue: 0.36)
        case .askNino: Color(red: 0.00, green: 0.44, blue: 0.82)
        case .report: Color(red: 0.96, green: 0.62, blue: 0.12)
        case .about: Color(red: 0.45, green: 0.50, blue: 0.60)
        case .reset: Color(red: 0.90, green: 0.30, blue: 0.28)
        }
    }

    /// Ayrı sayfası olanların yolu; Nino'ya Sor ve Hata Bildir sayfa (sheet) olarak açılır.
    var route: Route? {
        switch self {
        case .connection: .connection
        case .passcode: .passcode
        case .appearance: .appearance
        case .translation: .translation
        case .output: .output
        case .health: .health
        case .updates: .updates
        case .about: .about
        case .reset: .reset
        case .askNino, .report: nil
        }
    }
}

// MARK: Kapatma

private struct CloseSettingsKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// "Bitti": Ayarlar'ı ve açık alt sayfalarını bir kerede kapatıp ana ekrana döner.
    var closeSettings: (() -> Void)? {
        get { self[CloseSettingsKey.self] }
        set { self[CloseSettingsKey.self] = newValue }
    }
}

// MARK: Zemin

/// Koyu lacivert degrade ve iki yumuşak ışık (Mac'teki pencere zemininin koyu hâli).
struct SettingsBackground: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                LinearGradient(colors: [SettingsStyle.bgTop, SettingsStyle.bgBottom],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(SettingsStyle.glow.opacity(0.35))
                    .frame(width: w * 1.1, height: w * 1.1)
                    .blur(radius: 110)
                    .position(x: w * 0.15, y: h * 0.18)
                Circle()
                    .fill(SettingsStyle.glowDeep.opacity(0.55))
                    .frame(width: w * 1.3, height: w * 1.3)
                    .blur(radius: 130)
                    .position(x: w * 0.95, y: h * 0.85)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: Sayfa iskeleti

/// Ayarlar'ın ve alt sayfalarının iskeleti. Listede büyük "Ayarlar" başlığı; alt sayfada "‹ Ayarlar" geri düğmesi,
/// altında bölümün büyük simgesi ve adı. Sağ üstte her zaman "Bitti".
struct SettingsPage<Content: View>: View {
    var item: SettingsItem?
    var title: String?
    private let content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closeSettings) private var closeSettings

    init(item: SettingsItem? = nil, title: String? = nil, @ViewBuilder content: () -> Content) {
        self.item = item
        self.title = title
        self.content = content()
    }

    private var isList: Bool { item == nil && title == nil }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .readableColumn()
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.isPad ? 20 : 8)
                .padding(.bottom, 10)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if let item {
                        SettingsSectionHeader(item: item)
                    } else if let title {
                        Text(title).font(SettingsStyle.title).accessibilityAddTraits(.isHeader)
                    }
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .readableColumn()
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
        }
        .font(SettingsStyle.row)
        .foregroundStyle(SettingsStyle.text)
        .tint(SettingsStyle.accent)
        .background(SettingsBackground())
        .environment(\.colorScheme, .dark)
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack {
            if isList {
                Text(L("settings.title"))
                    .font(SettingsStyle.title)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Button { dismiss() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.backward").font(.system(size: 16, weight: .semibold))
                        Text(L("settings.back"))
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SettingsStyle.accentText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 8)
            Button(L("settings.done")) {
                if let closeSettings { closeSettings() } else { dismiss() }
            }
            .buttonStyle(SettingsButtonStyle(kind: .primary))
        }
        .frame(minHeight: 48)
    }
}

/// Bölüm sayfasının başı: 40'lık renkli kare + 28 pt kalın ad.
struct SettingsSectionHeader: View {
    let item: SettingsItem

    var body: some View {
        HStack(spacing: 12) {
            SettingsIcon(symbol: item.symbol, color: item.color, large: true)
            Text(item.title)
                .font(SettingsStyle.title)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// Renkli yuvarlak kare simge: listede 30 pt (geçişli), bölüm başında 40 pt (düz, gölgeli).
struct SettingsIcon: View {
    let symbol: String
    let color: Color
    var large = false

    var body: some View {
        let size: CGFloat = large ? 40 : 30
        let shape = RoundedRectangle(cornerRadius: large ? 11 : 8, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: large ? 18 : 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                if large {
                    shape.fill(color).shadow(color: color.opacity(0.45), radius: 10, y: 4)
                } else {
                    shape.fill(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .top, endPoint: .bottom))
                }
            }
            .accessibilityHidden(true)
    }
}

// MARK: Kartlar ve satırlar

extension View {
    /// Yarı saydam cam kart zemini: koyu dolgu + ince beyaz kenar.
    func settingsGlass(cornerRadius: CGFloat = SettingsStyle.cardRadius) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(shape.fill(.ultraThinMaterial))
            .background(shape.fill(SettingsStyle.glassFill))
            .clipShape(shape)
            .overlay(shape.strokeBorder(SettingsStyle.glassEdge, lineWidth: 1).allowsHitTesting(false))
    }
}

/// İçeriği 16 pt iç boşlukla saran kart; `title` verilirse üstte kalın başlık.
struct SettingsCard<Content: View>: View {
    var title: String?
    private let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(SettingsStyle.headline) }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .settingsGlass()
    }
}

/// Satırları ince ayırıcılarla dizen kart (iç boşluksuz; satırlar kendi boşluğunu taşır).
struct SettingsListCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .settingsGlass()
    }
}

/// Satırlar arasındaki ince çizgi; simgeli satırlarda simgenin sağından başlar.
struct SettingsDivider: View {
    var inset: CGFloat = 58

    var body: some View {
        Rectangle().fill(SettingsStyle.border.opacity(0.6)).frame(height: 1).padding(.leading, inset)
    }
}

/// Simge + başlık (+ değer) + › satırı.
struct SettingsNavRow: View {
    var symbol: String?
    var color: Color = SettingsStyle.surface2
    let title: String
    var detail: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let symbol { SettingsIcon(symbol: symbol, color: color) }
                Text(title).foregroundStyle(SettingsStyle.text).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let detail {
                    Text(verbatim: detail)
                        .foregroundStyle(SettingsStyle.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(SettingsStyle.secondary.opacity(0.7))
            }
            .font(SettingsStyle.row)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: SettingsStyle.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowPressStyle())
    }
}

/// Satıra basılınca hafif aydınlanma.
struct SettingsRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.white.opacity(configuration.isPressed ? 0.08 : 0))
    }
}

/// Başlık (+ açıklama) ve anahtar.
struct SettingsToggleRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(SettingsStyle.row)
                if let detail { SettingsHint(detail) }
            }
        }
        .tint(SettingsStyle.accent)
    }
}

/// Küçük, soluk açıklama yazısı.
struct SettingsHint: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(SettingsStyle.caption)
            .foregroundStyle(SettingsStyle.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Koyu bölmeli seçici (Mac'teki bölmeli düğmeler gibi).
struct SettingsSegment<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, title in
                let selected = value == selection
                Button { withAnimation(.snappy(duration: 0.2)) { selection = value } } label: {
                    Text(title)
                        .font(.system(size: 14, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? SettingsStyle.text : SettingsStyle.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(LinearGradient(colors: [SettingsStyle.accent, SettingsStyle.deepNavy],
                                                         startPoint: .top, endPoint: .bottom))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: SettingsStyle.controlRadius, style: .continuous).fill(SettingsStyle.surface2))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Kaydırıcı: başlık, kaydırıcı, iki uçta etiket.
struct SettingsSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var minLabel: String?
    var maxLabel: String?
    var valueText: String?
    var onEditingChanged: (Bool) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer(minLength: 0)
                if let valueText { Text(verbatim: valueText).foregroundStyle(SettingsStyle.secondary) }
            }
            Slider(value: $value, in: range, onEditingChanged: onEditingChanged).tint(SettingsStyle.accent)
            if let minLabel, let maxLabel {
                HStack {
                    Text(minLabel)
                    Spacer(minLength: 0)
                    Text(maxLabel)
                }
                .font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
            }
        }
    }
}

/// Koyu metin kutusu zemini (anahtar, şifre).
struct SettingsFieldBackground: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsStyle.controlRadius, style: .continuous)
        content
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(shape.fill(SettingsStyle.surface2))
            .overlay(shape.strokeBorder(SettingsStyle.border, lineWidth: 1))
    }
}

/// Düğmeler: birincil (mavi degrade), ikincil (cam), tehlikeli (kırmızı).
struct SettingsButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, danger }
    var kind: Kind
    var fullWidth = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let pressed = configuration.isPressed
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 44)
            .background {
                switch kind {
                case .primary:
                    shape.fill(LinearGradient(colors: [pressed ? SettingsStyle.accentHi : SettingsStyle.accent, SettingsStyle.deepNavy],
                                              startPoint: .top, endPoint: .bottom))
                        .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                        .shadow(color: SettingsStyle.accent.opacity(pressed ? 0.15 : 0.45), radius: 14, y: 4)
                case .secondary:
                    shape.fill(SettingsStyle.glassFill)
                        .overlay(shape.strokeBorder(SettingsStyle.glassEdge, lineWidth: 1))
                case .danger:
                    shape.fill(SettingsStyle.dangerSoft)
                        .overlay(shape.strokeBorder(SettingsStyle.danger.opacity(0.35), lineWidth: 1))
                }
            }
            .opacity(isEnabled ? (pressed ? 0.85 : 1) : 0.5)
            .contentShape(shape)
    }

    private var foreground: Color {
        switch kind {
        case .primary: .white
        case .secondary: SettingsStyle.text
        case .danger: SettingsStyle.danger
        }
    }
}

/// Dil seçici: koyu kapsül içinde bayrak ve dilin kendi adı.
struct SettingsLanguageMenu: View {
    @Binding var selection: String

    var body: some View {
        Menu {
            ForEach(Languages.all, id: \.code) { language in
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { selection = language.code }
                } label: {
                    if language.code == Languages.normalized(selection) {
                        Label { Text(verbatim: language.flag + "  " + language.name) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: language.flag + "  " + language.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: Languages.flag(selection)).font(.system(size: 18))
                Text(verbatim: Languages.nativeName(selection)).font(SettingsStyle.headline)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).opacity(0.7)
            }
            .foregroundStyle(SettingsStyle.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(Capsule().fill(SettingsStyle.surface2))
            .overlay(Capsule().strokeBorder(SettingsStyle.border, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: Languages.nativeName(selection)))
    }
}
