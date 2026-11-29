// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Yeni sürüm haberi: ana ekranın en üstünde renkli kart, maskot, "Yeni sürüm hazır · 28 MB" ve tek "Güncelle".
/// Uygulamayı hiçbir zaman kilitlemez; sürüm desteklenmiyorsa (`unsupported`) daha vurgulu. Kapatılırsa ertesi açılışta
/// yeniden çıkar.
struct AppUpdateCard: View {
    @EnvironmentObject private var model: AppModel
    let notice: UpdateNotice
    var unsupported = false
    @State private var opening = false

    private var title: String {
        let base = unsupported ? L("update.required.title") : L("update.optional.title")
        return AppUpdate.sizeText(notice.sizeMB).map { "\(base) · \($0)" } ?? base
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let colors = unsupported ? [Color(rgb: 0xC2410C), Color(rgb: 0x9F1239)] : [SettingsStyle.accent, SettingsStyle.deepNavy]
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                BotFace(size: 40, floating: false)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Color.white))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.weight(.bold)).foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(unsupported ? L("update.required.body") : L("update.optional.body", notice.latest))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { withAnimation { model.dismissUpdateCard() } } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                        .frame(width: 32, height: 32).background(Circle().fill(Color.white.opacity(0.2)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L("update.later")))
            }
            ForEach(Array(notice.notes.prefix(3).enumerated()), id: \.offset) { _, note in
                Label(note, systemImage: "sparkle").font(.subheadline).foregroundStyle(.white)
            }
            Button { opening = true } label: {
                Text(L("update.button")).font(.headline).foregroundStyle(colors[0])
                    .frame(maxWidth: .infinity).frame(height: unsupported ? 54 : 48)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(shape.fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
        // Koyu zeminde kartın kenarı seçilsin diye ince açık çizgi (zorunluda daha kalın).
        .overlay(shape.strokeBorder(Color.white.opacity(unsupported ? 0.5 : 0.22), lineWidth: unsupported ? 2 : 1))
        .shadow(color: colors[0].opacity(unsupported ? 0.45 : 0.3), radius: unsupported ? 22 : 16, y: 8)
        .storeOpening(isPresented: $opening, notice: notice)
    }
}

/// TV'deki Nino eski: aynı tarzda renkli kart; tek tuş kurulum sayfasını açar ve güncellemeyi kendiliğinden başlatır
/// (ilerleme yüzde + MB). En düşük sürümün altındaysa daha vurgulu, ama çeviriyi engellemez.
struct TVUpdateBanner: View {
    let offer: TVUpdateOffer
    var unsupported = false
    let onUpdate: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let colors = unsupported ? [Color(rgb: 0xC2410C), Color(rgb: 0x9F1239)] : [Color(rgb: 0xB45309), Color(rgb: 0xC2410C)]
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(unsupported ? L("tv.block.title") : L("tv.update.title")).font(.headline).foregroundStyle(.white)
            } icon: {
                Image(systemName: "tv.badge.wifi").foregroundStyle(.white)
            }
            Text(L("tv.update.versions", offer.installed, offer.available)).font(.subheadline).foregroundStyle(.white.opacity(0.92))
            Button(action: onUpdate) {
                Text(L("tv.update.button")).font(.headline).foregroundStyle(colors[0])
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(shape.fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
        .overlay(shape.strokeBorder(Color.white.opacity(unsupported ? 0.5 : 0.22), lineWidth: unsupported ? 2 : 1))
        .shadow(color: colors[0].opacity(0.3), radius: 14, y: 6)
    }
}

/// Güncelle'ye basınca kısa ara ekran: dönen gösterge + "App Store açılıyor… (boyut)", sonra mağaza sayfası açılır.
private struct StoreOpening: ViewModifier {
    @Binding var isPresented: Bool
    let notice: UpdateNotice
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented) {
            VStack(spacing: 18) {
                ProgressView().controlSize(.large).tint(SettingsStyle.accentHi)
                Text(L("update.opening")).font(SettingsStyle.headline).foregroundStyle(SettingsStyle.text)
                if let size = AppUpdate.sizeText(notice.sizeMB) {
                    Text(L("update.size", size)).font(SettingsStyle.row).foregroundStyle(SettingsStyle.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, DS.Space.screen)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SettingsBackground())
            .environment(\.colorScheme, .dark)
            .preferredColorScheme(.dark)
            .task {
                try? await Task.sleep(for: .milliseconds(1200))
                openURL(notice.url)
                try? await Task.sleep(for: .seconds(2))
                isPresented = false
            }
        }
    }
}

extension View {
    func storeOpening(isPresented: Binding<Bool>, notice: UpdateNotice) -> some View {
        modifier(StoreOpening(isPresented: isPresented, notice: notice))
    }
}

/// TV kurulumu sürerken paket aktarımı: yüzde ve MB (indirme ya da TV'ye gönderim). Koyu sayfada koyu renklerle çizilir.
struct TransferProgressLine: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            if let s = TVTransfer.shared.current {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: s.fraction).tint(dark ? SettingsStyle.accent : DS.Palette.accent)
                    Text(verbatim: Self.text(s))
                        .font(DS.Font.caption.monospacedDigit())
                        .foregroundStyle(dark ? SettingsStyle.secondary : DS.Palette.secondary)
                }
            }
        }
    }

    /// "İndiriliyor · %45 · 12,3 / 27,0 MB" biçimi (yüzde ve MB sayıları dilden bağımsız).
    static func text(_ s: TVTransfer.State) -> String {
        let mb = { (b: Int64) in String(format: "%.1f", Double(b) / 1_048_576) }
        let label = s.kind == .download ? L("tvi.progress.download") : L("tvi.progress.upload")
        return "\(label) · \(Int((s.fraction * 100).rounded()))% · \(mb(s.done)) / \(mb(s.total)) MB"
    }
}
