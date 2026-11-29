// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI
import UIKit

/// Tam ekran altyazı: simsiyah zemin, alta yaslı büyük yazı. iPhone'da yatay açılır, parlaklık kısılır.
struct SubtitleScreen: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var savedBrightness: CGFloat?

    private var baseSize: CGFloat { DS.isPad ? 60 : 36 }
    /// TV sayfasıyla aynı önceki satır kuralı (apps/tv-web caption.js: older/old/yeni, %80, en eski 0,6).
    static let maxLines = 3
    static let previousScale: CGFloat = 0.8
    static let oldestOpacity = 0.6
    private var font: SubtitleTypeface { model.settings.style.font }
    private var textColor: Color { model.settings.style.isYellow ? DS.Palette.subtitleYellow : .white }

    /// Üst satır (durum + kapat) yüksekliği; kartlar bunun altında başlar, asla çakışmaz.
    private var topBar: CGFloat { DS.isPad ? 92 : 54 }
    /// Durum satırı ve alttaki not birkaç saniye görünür, sonra kaybolur (ekrana dokununca yeniden).
    @State private var chromeVisible = true
    /// Altyazı bloğunun ölçülen yüksekliği (kutu bunun üstünde kalır).
    @State private var subtitleHeight: CGFloat = 0
    @State private var chromeTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { geo in
                // Alttaki ~%35 her zaman altyazının; kutu üst satırın altından buraya kadar, en çok ~%55 yükseklik.
                let subtitleZone = geo.size.height * 0.35
                let bottomPad: CGFloat = DS.isPad ? 64 : 30
                // Altyazı %35'ten uzunsa (iki büyük satır + önceki satır) kutu onun ölçülen yüksekliği kadar küçülür.
                let used = max(subtitleZone - bottomPad, subtitleHeight)
                let boxMax = max(60, min(geo.size.height * 0.55, geo.size.height - bottomPad - used - topBar - 12))
                VStack(spacing: 0) {
                    MobileCardsView(boxes: cards.boxes, scale: model.settings.style.scale, typeface: font, maxHeight: boxMax)
                        .environment(\.layoutDirection, Languages.direction(for: model.settings.targetLanguage))
                        .padding(.top, topBar)
                    Spacer(minLength: 8)
                    VStack(spacing: 6) {
                        MobileHintsView(hints: cards.hints, scale: model.settings.style.scale, typeface: font,
                                        subtitleSize: baseSize * model.settings.style.scale)
                            .environment(\.layoutDirection, Languages.direction(for: model.settings.targetLanguage))
                        if model.isDemo {
                            if let line = model.demoLine?.translation { subtitle(line, last: true, fading: false) }
                        } else {
                            // TV sayfası gibi (tv-web 5dc14c48): ekranda en çok üç satır; en eskisi daha soluk.
                            let shown = Array(model.stack.lines.suffix(Self.maxLines))
                            ForEach(Array(shown.enumerated()), id: \.element.id) { i, line in
                                subtitle(BalancedWrap.wrap(line.text), last: i == shown.count - 1, fading: line.fading)
                                    .opacity(shown.count == Self.maxLines && i == 0 ? Self.oldestOpacity : 1)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { g in Color.clear.preference(key: SubtitleHeightKey.self, value: g.size.height) })
                    .frame(minHeight: subtitleZone - bottomPad, alignment: .bottom)
                }
                .padding(.horizontal, DS.isPad ? 60 : 28)
                .padding(.bottom, bottomPad)
                .frame(width: geo.size.width, height: geo.size.height)
                .onPreferenceChange(SubtitleHeightKey.self) { subtitleHeight = $0 }
            }

            if let problem = model.problemText {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text(problem)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: 520)
                .padding(20)
                .allowsHitTesting(false)
                .accessibilityElement(children: .combine)
            }

            VStack {
                HStack(alignment: .center) {
                    statusLine.opacity(chromeVisible ? 1 : 0)
                    Spacer(minLength: 0)
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                            .frame(width: 36, height: 36).background(Circle().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L("common.close.alt")))
                }
                .frame(height: 36)
                Spacer(minLength: 0)
                Text(L("phone.keepon.note"))
                    .font(DS.Font.caption)
                    .foregroundStyle(.white.opacity(0.35))
                    .opacity(chromeVisible ? 1 : 0)
                    .padding(.bottom, 2)
            }
            .padding(.horizontal, DS.isPad ? 40 : 16)
            .padding(.top, DS.isPad ? 28 : 10)
        }
        .contentShape(Rectangle())
        .onTapGesture { showChrome() }
        .onChange(of: model.link) { _, _ in showChrome() }
        .onAppear { showChrome() }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .environment(\.layoutDirection, .leftToRight)
        // Telefon/harita/görev kartları da Japonca dizilir (kanji Çince glif olmaz).
        .typesettingLanguage(Locale.Language(identifier: "ja"), isEnabled: Languages.normalized(model.settings.targetLanguage) == "ja")
        .onAppear {
            Orientation.request(.landscape)
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = min(UIScreen.main.brightness, 0.4)
        }
        .onDisappear {
            Orientation.request(.portrait)
            if let savedBrightness { UIScreen.main.brightness = savedBrightness }
        }
    }

    private var cards: (boxes: [MobileCard], hints: [MobileHint]) {
        MobileCards.build(model.screenElements, order: model.screenCardOrder.keys)
    }

    /// Son satırda konuşan adı ("KIRK: …") sarı; önceki satırlar gri.
    private func lineText(_ text: String, last: Bool) -> Text {
        let prepared = TextDirection.prepared(text)
        // `⟦sözcük⟧` vurgusu TV'deki gibi pembe (yalnız son satırda; önceki satır gri kalır).
        let body: (String) -> Text = { last ? IconText.text($0, icons: []) : Text(verbatim: IconText.plain($0)) }
        guard last, let (speaker, rest) = Speaker.split(prepared) else { return body(prepared) }
        return Text(verbatim: speaker).foregroundColor(DS.Palette.subtitleYellow) + body(rest)
    }

    private func subtitle(_ text: String, last: Bool, fading: Bool) -> some View {
        // Önceki satırlar altyazı boyunun %80'i (TV sayfasıyla aynı).
        let size = baseSize * model.settings.style.scale * (last ? 1 : Self.previousScale)
        return lineText(text, last: last)
            .font(font.font(size: size))
            .tracking(font.tracking(size: size))
            .foregroundStyle(last ? textColor : Color(rgb: 0x7C7A76))
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.5)
            // Altyazı hiç kesilmez; yer darsa üstteki kutular küçülür.
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            .opacity(fading ? 0.4 : 1)
            .subtitleDirection(for: text)
            .transition(.opacity)
    }

    /// Tek, küçük, soluk durum satırı (kartlarla çakışmaz; birkaç saniye sonra gizlenir).
    private var statusLine: some View {
        let streaming = model.link == .streaming || model.isDemo
        let text: String = {
            if model.isDemo { return L("demo.status") }
            if model.link != .streaming {
                return model.problemText == nil ? model.consoleStatusText : L("status.connecting")
            }
            return model.settings.packsActive ? L("status.ps5.packs") : L("status.ps5.connected")
        }()
        return HStack(spacing: 6) {
            Circle().fill(streaming ? DS.Palette.success : Color.orange).frame(width: 7, height: 7)
            Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
        }
    }

    private func showChrome() {
        withAnimation(.easeOut(duration: 0.2)) { chromeVisible = true }
        chromeTask?.cancel()
        chromeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, model.link == .streaming || model.isDemo else { return }
            withAnimation(.easeInOut(duration: 0.6)) { chromeVisible = false }
        }
    }
}

/// Altyazının başındaki konuşan adı: iki nokta üst üsteden önce, küçük harfsiz, en çok 24 karakter.
enum Speaker {
    static func split(_ text: String) -> (String, String)? {
        guard let colon = text.firstIndex(where: { $0 == ":" || $0 == "：" }) else { return nil }
        let name = text[..<colon]
        let letters = name.filter(\.isLetter)
        guard (2...24).contains(name.count), letters.count >= 2, !name.contains("\n"),
              letters.allSatisfy({ !$0.isLowercase }) else { return nil }
        return (String(text[...colon]), String(text[text.index(after: colon)...]))
    }
}

private struct SubtitleHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
