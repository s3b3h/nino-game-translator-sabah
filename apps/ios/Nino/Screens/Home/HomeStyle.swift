// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Ana ekrana özel koyu renkler (Mac ana penceresinin koyu görünüşü). Uygulamanın geri kalanı açık temada kalır;
/// bu değerler yalnız ana ekranda kullanılır.
enum HomeStyle {
    static let text = Color(rgb: 0xF2F5FB)
    static let secondary = Color(rgb: 0x9DA9C6)
    static let tertiary = Color(rgb: 0x6B7796)
    static let accent = Color(rgb: 0x2D8CFF)
    static let live = Color(rgb: 0x30C578)
    static let warning = Color(rgb: 0xF5A524)
    static let edge = Color.white.opacity(0.12)
    static let glass = Color.white.opacity(0.08)

    /// Ana ekrandaki sürüm: tam sürüm, başında "V" ("4.5.4" → "V4.5.4"). Eskiden "V4.5"e kısaltılıyordu; kullanıcı hangi
    /// düzeltmenin geldiğini göremiyordu.
    static func shortVersion(_ version: String) -> String {
        let v = version.trimmingCharacters(in: .whitespaces)
        return v.isEmpty ? "" : "V" + v
    }
}

/// Mac penceresinin koyu lacivert zemini: çapraz degrade ve iki yumuşak ışık lekesi.
struct HomeBackground: View {
    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                LinearGradient(colors: [Color(red: 0.02, green: 0.04, blue: 0.10), Color(red: 0.04, green: 0.09, blue: 0.22)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(red: 0, green: 0.44, blue: 0.82).opacity(0.30), .clear],
                               center: UnitPoint(x: 0.12, y: 0.10), startRadius: 0,
                               endRadius: max(size.width, size.height) * 0.6)
                RadialGradient(colors: [Color(red: 0, green: 0.13, blue: 0.36).opacity(0.55), .clear],
                               center: UnitPoint(x: 0.92, y: 0.90), startRadius: 0,
                               endRadius: max(size.width, size.height) * 0.7)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Başlık: logo, "Nino / GAME TRANSLATOR" ve kısa sürüm hapı.
struct HomeBrand: View {
    var compact = false

    var body: some View {
        let version = HomeStyle.shortVersion(AppInfo.version)
        HStack(spacing: 8) {
            NinoLogo(size: compact ? 40 : 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "Nino")
                    .font(.system(size: compact ? 21 : 24, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeStyle.text)
                Text(verbatim: "GAME TRANSLATOR")
                    .font(.system(size: compact ? 8.5 : 9.5, weight: .semibold, design: .rounded))
                    .tracking(compact ? 2 : 2.4)
                    .foregroundStyle(HomeStyle.secondary)
                if !version.isEmpty {
                    Text(verbatim: version)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(HomeStyle.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(HomeStyle.secondary.opacity(0.14)))
                        .padding(.top, 2)
                }
            }
            .fixedSize()
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Nino Game Translator \(AppInfo.version)"))
    }
}

/// Başlığın sağındaki yuvarlak koyu cam düğme (Geçmiş, Ayarlar).
struct HomeRoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(HomeStyle.text)
                .frame(width: 44, height: 44)
                .background(Circle().fill(HomeStyle.glass))
                .overlay(Circle().strokeBorder(HomeStyle.edge, lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

/// Alt şeritteki durum öğesi (Mac `StatusItem`): 7'lik nokta, yarı kalın başlık, ikincil değer.
/// Bir durumun noktası, adı ve değeri.
struct HomeStatusState: Equatable {
    let color: Color
    let title: String
    let value: String
    var blinking = false
    /// Değer sığmazsa (ör. uzun oyun adı) gösterilecek kısa biçim.
    var shortValue: String? = nil
}

/// Telefon kartındaki durum hücresi: üstte nokta ve ad, altta durum. Hücreler eşit genişlikte.
struct HomeStatusCell: View {
    let state: HomeStatusState

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                HomeDot(color: state.color, blinking: state.blinking)
                Text(verbatim: state.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeStyle.text)
                    .lineLimit(1)
            }
            ViewThatFits(in: .horizontal) {
                Text(verbatim: state.value).fixedSize()
                if let short = state.shortValue { Text(verbatim: short).fixedSize() }
                Text(verbatim: state.shortValue ?? state.value).lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 12))
            .foregroundStyle(HomeStyle.secondary)
            .padding(.leading, 13)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct HomeStatusItem: View {
    let color: Color
    var blinking = false
    let title: String
    let value: String

    init(color: Color, blinking: Bool = false, title: String, value: String) {
        self.color = color; self.blinking = blinking; self.title = title; self.value = value
    }

    init(state: HomeStatusState) {
        self.init(color: state.color, blinking: state.blinking, title: state.title, value: state.value)
    }

    var body: some View {
        HStack(spacing: 7) {
            HomeDot(color: color, blinking: blinking)
            Text(verbatim: title).fontWeight(.semibold).foregroundStyle(HomeStyle.text)
                .lineLimit(1).fixedSize()
            Text(verbatim: value).foregroundStyle(HomeStyle.secondary)
                .lineLimit(1).truncationMode(.tail)
        }
        .font(.system(size: 14))
        .accessibilityElement(children: .combine)
    }
}

/// Yanıp sönebilen durum noktası.
struct HomeDot: View {
    let color: Color
    var blinking = false
    var size: CGFloat = 7
    @State private var dim = false

    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
            .opacity(blinking && dim ? 0.3 : 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
            }
    }
}

extension View {
    /// Açık zeminli uyarı kartlarını koyu ana ekranda okunur kılan düz açık zemin.
    func homeLightCard(cornerRadius: CGFloat = 22) -> some View {
        background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Color.white.opacity(0.94)))
    }
}
