// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import SwiftUI

/// TV'ye giden ekran öğelerinin (`screen`) telefondaki sade, siyah-beyaz karşılığı. Oyun görüntüsü yok; yalnız yazı.
/// Ortak tarif: side-session-notes "mobil-yatay.md" (Android aynı kuralları uygular).
enum MobileCard: Equatable, Identifiable {
    struct Bubble: Equatable {
        var text: String
        var icons: [LinkIcon]
        /// Bizim gönderdiğimiz (sağda, beyaz); değilse gelen (solda, koyu gri).
        var outgoing: Bool
    }

    /// Oyundaki telefon: kişi adı başlığı ve balonlar (yukarıdan aşağı).
    case phone(title: String?, bubbles: [Bubble])
    /// Harita görev kartı: başlık + açıklama (+ varsa hedef satırı).
    case map(title: String, body: [String], icons: [LinkIcon])
    /// Mesaj ya da arama kartı: tek satır.
    case line(kind: GameReading.ScreenElement.Kind, text: String, icons: [LinkIcon])

    var id: String {
        switch self {
        case .phone: "phone"
        case .map: "map"
        case let .line(kind, _, _): kind.rawValue
        }
    }
}

/// Görev şeridi, köşe ve tuş ipucu: altyazının hemen üstünde küçük ince satır.
struct MobileHint: Equatable, Identifiable {
    var id: String
    var text: String
    var icons: [LinkIcon]
}

enum MobileCards {
    /// Aynı anda en çok bu kadar kutu.
    static let maxBoxes = 2

    /// Öğe listesinden kutular ve ince satırlar. Kutuların sırası `order` (en yeni önce) ile verilir.
    static func build(_ elements: [GameReading.ScreenElement], order: [String]) -> (boxes: [MobileCard], hints: [MobileHint]) {
        var boxes: [MobileCard] = []
        let phone = elements.filter { $0.kind == .phone }
        if !phone.isEmpty, let card = phoneCard(phone) { boxes.append(card) }
        for e in elements where e.kind == .map && !e.text.isEmpty {
            let lines = e.text.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard let title = lines.first else { continue }
            boxes.append(.map(title: title, body: Array(lines.dropFirst()), icons: e.icons))
        }
        for e in elements where (e.kind == .messageCard || e.kind == .callCard) && !e.text.isEmpty {
            boxes.append(.line(kind: e.kind, text: e.text.replacingOccurrences(of: "\n", with: " · "), icons: e.icons))
        }
        let rank = { (c: MobileCard) in order.firstIndex(of: c.id) ?? Int.max }
        boxes.sort { rank($0) < rank($1) }
        let hints = elements.filter { [.questStrip, .corner, .hint].contains($0.kind) && !$0.text.isEmpty }
            .sorted { ($0.kind == .questStrip ? 0 : 1, $0.id) < ($1.kind == .questStrip ? 0 : 1, $1.id) }
            .map { MobileHint(id: "\($0.kind.rawValue):\($0.id)", text: $0.text.replacingOccurrences(of: "\n", with: " · "), icons: $0.icons) }
        return (Array(boxes.prefix(maxBoxes)), Array(hints.prefix(2)))
    }

    /// Telefon paneli: `01-baslik` başlık, `00-zemin` sütun; balon sütunun sağ yarısındaysa gidendir.
    static func phoneCard(_ elements: [GameReading.ScreenElement]) -> MobileCard? {
        let title = elements.first { $0.id == "01-baslik" }?.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let column = elements.first { $0.style.backdrop }?.box
        let bubbles = elements
            .filter { !$0.style.backdrop && $0.id != "01-baslik" && !$0.text.isEmpty }
            .sorted { $0.box.top < $1.box.top }
            .map { e -> MobileCard.Bubble in
                let outgoing = column.map { e.box.midX > ($0.left + $0.right) / 2 && e.box.left > $0.left + ($0.right - $0.left) * 0.2 } ?? false
                return MobileCard.Bubble(text: e.text, icons: e.icons, outgoing: outgoing)
            }
        guard !bubbles.isEmpty else { return nil }
        return .phone(title: title?.isEmpty == false ? title : nil, bubbles: bubbles)
    }
}

/// Kutuların görünme sırası: ilk görüldüğü an (en yeni önce). Kaybolan unutulur.
struct MobileCardOrder: Equatable {
    private(set) var keys: [String] = []

    mutating func update(_ elements: [GameReading.ScreenElement]) {
        var present: [String] = []
        if elements.contains(where: { $0.kind == .phone && !$0.text.isEmpty }) { present.append("phone") }
        for kind in [GameReading.ScreenElement.Kind.map, .messageCard, .callCard] where elements.contains(where: { $0.kind == kind }) {
            present.append(kind.rawValue)
        }
        keys.removeAll { !present.contains($0) }
        for k in present where !keys.contains(k) { keys.insert(k, at: 0) }
    }
}

// MARK: - Yazı (tuş simgeleri satır içinde)

enum IconText {
    /// `⟦T1⟧` yer tutucuları simgeyle, `⟦sözcük⟧` vurgu olarak; bilinmeyen simge gösterilmez (TV ile aynı).
    static func text(_ raw: String, icons: [LinkIcon], highlight: Color = Color(rgb: 0xFF5FB2)) -> Text {
        var out = Text(verbatim: "")
        var rest = Substring(raw)
        while let open = rest.range(of: "⟦"), let close = rest[open.upperBound...].range(of: "⟧") {
            out = out + Text(verbatim: String(rest[..<open.lowerBound]))
            let token = String(rest[open.upperBound..<close.lowerBound])
            if token.range(of: #"^T\d{1,2}$"#, options: .regularExpression) != nil {
                if let icon = icons.first(where: { $0.id == token }) { out = out + glyph(icon) }
            } else {
                out = out + Text(verbatim: token).foregroundColor(highlight)
            }
            rest = rest[close.upperBound...]
        }
        return out + Text(verbatim: String(rest))
    }

    /// Vurgu işaretleri atılmış düz metin (`⟦sözcük⟧` → `sözcük`, simge yer tutucusu düşer).
    static func plain(_ raw: String) -> String {
        guard raw.contains("⟦") else { return raw }
        let noIcons = raw.replacingOccurrences(of: #"⟦T\d{1,2}⟧\s?"#, with: "", options: .regularExpression)
        return noIcons.replacingOccurrences(of: "⟦", with: "").replacingOccurrences(of: "⟧", with: "")
    }

    /// Bilinen tuş adları SF Symbols ile; omuz tuşları kısa yazı; görüntülü simge ■.
    static func glyph(_ icon: LinkIcon) -> Text {
        let name = icon.name?.lowercased() ?? ""
        let symbol: String? = switch name {
        case "cross": "xmark.circle"
        case "circle": "circle.circle"
        case "square": "square.circle"
        case "triangle": "triangle.circle"
        case "dpad-up": "dpad.up.filled"
        case "dpad-down": "dpad.down.filled"
        case "dpad-left": "dpad.left.filled"
        case "dpad-right": "dpad.right.filled"
        case "dpad": "dpad"
        case "touchpad": "rectangle.roundedtop"
        case "options": "line.3.horizontal.circle"
        case "create": "square.and.arrow.up.circle"
        default: nil
        }
        if let symbol { return Text(Image(systemName: symbol)) }
        if ["l1", "l2", "l3", "r1", "r2", "r3"].contains(name) { return Text(verbatim: "[\(name.uppercased())]").bold() }
        return Text(verbatim: icon.png != nil ? "■" : "")
    }
}

// MARK: - Görünüm (TV sayfasının tasarım dili: apps/tv-web nino.css "Ekran çevirisi")

/// Yatay altyazı ekranının üstündeki tek kutu: en yeni öğe kutuda, öteki (varsa) kutunun üstünde küçük sekme; sekmeye
/// dokununca yer değiştirirler. İçerik sığarsa tamamı, sığmazsa kutu `maxHeight`'ta kalır ve kaydırılır (telefon
/// sohbetinde en yeni mesaj altta görünür; kullanıcı kaydırıp 5 sn dokunmazsa en yeniye döner).
struct MobileCardsView: View {
    let boxes: [MobileCard]
    var scale: Double = 1
    var typeface: SubtitleTypeface = .modern
    var maxHeight: CGFloat = 220

    @State private var chosen: String?

    private var size: CGFloat { max(DS.isPad ? 22 : 18, (DS.isPad ? 22 : 18) * scale) }
    private var current: MobileCard? { boxes.first { $0.id == chosen } ?? boxes.first }
    private var others: [MobileCard] { boxes.filter { $0.id != current?.id } }

    var body: some View {
        VStack(spacing: 6) {
            if !others.isEmpty {
                HStack(spacing: 6) {
                    ForEach(others) { card in
                        Button { withAnimation(.easeInOut(duration: 0.25)) { chosen = card.id } } label: { tab(card) }
                            .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
                .transition(.opacity)
            }
            if let current {
                CardBox(card: current, size: size, typeface: typeface, maxHeight: max(60, maxHeight - (others.isEmpty ? 0 : 34)))
                    .id(current.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
        }
        .frame(maxWidth: DS.isPad ? 720 : 560)
        .animation(.easeInOut(duration: 0.3), value: boxes)
        // Yeni bir öğe gelince en yenisi kutuya geçer.
        .onChange(of: boxes.first?.id) { _, _ in chosen = nil }
    }

    /// Küçük sekme: "Dunk · ✉︎" gibi simge + kısa ad.
    private func tab(_ card: MobileCard) -> some View {
        let (symbol, label): (String, String) = switch card {
        case let .phone(title, _): ("message.fill", title ?? "")
        case let .map(title, _, _): ("map.fill", title)
        case let .line(kind, text, _): (kind == .callCard ? "phone.fill" : "envelope.fill", text)
        }
        return HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
            if !label.isEmpty { Text(verbatim: label).font(typeface.font(size: 14)).lineLimit(1) }
        }
        .foregroundStyle(.white.opacity(0.75))
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(maxWidth: 200)
        .background(Capsule().fill(Color(rgb: 0x16161C)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }
}

/// Tek düzgün kutu: koyu zemin, ince kenar, yuvarlak köşe. İçerik ölçülür; uzunsa kaydırılır ve kenarlar solar.
private struct CardBox: View {
    let card: MobileCard
    let size: CGFloat
    let typeface: SubtitleTypeface
    let maxHeight: CGFloat

    @State private var contentHeight: CGFloat = 0
    @State private var lastTouch = Date.distantPast
    @State private var returnTask: Task<Void, Never>?

    private static let fill = Color(rgb: 0x16161C)
    private static let ink = Color(rgb: 0xF2F2F5)
    private var scrolls: Bool { contentHeight > bodyMax + 0.5 }
    private var isChat: Bool { if case .phone = card { true } else { false } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 0) {
            // Telefon sohbetinde kişi adı kutunun üstünde sabit; kaydırınca gitmez.
            if case let .phone(title?, _) = card {
                Text(verbatim: title).font(typeface.font(size: size, weight: .bold)).foregroundStyle(.white)
                    .lineLimit(1).frame(maxWidth: .infinity)
                    .padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 6)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1).padding(.horizontal, 14) }
                    .background(GeometryReader { g in Color.clear.preference(key: HeaderKey.self, value: g.size.height) })
            }
            scroller
        }
        .onPreferenceChange(HeaderKey.self) { headerHeight = $0 }
        .background(shape.fill(Self.fill))
        .overlay(shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
        .clipShape(shape)
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }

    @State private var headerHeight: CGFloat = 0
    private var bodyMax: CGFloat { max(40, maxHeight - headerHeight) }

    private var scroller: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                content
                    .background(GeometryReader { g in Color.clear.preference(key: HeightKey.self, value: g.size.height) })
                Color.clear.frame(height: 0).id("end")
            }
            .scrollDisabled(!scrolls)
            .frame(height: min(max(contentHeight, 1), bodyMax))
            .mask(fadeMask)
            .onPreferenceChange(HeightKey.self) { h in
                contentHeight = h
                if isChat { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onAppear { if isChat { DispatchQueue.main.async { proxy.scrollTo("end", anchor: .bottom) } } }
            .onChange(of: card) { _, _ in
                guard isChat, Date().timeIntervalSince(lastTouch) > 5 else { return }
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("end", anchor: .bottom) }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 2).onChanged { _ in
                lastTouch = Date()
                guard isChat else { return }
                // Kullanıcı kaydırdıysa 5 sn dokunulmazsa en yeni mesaja dönülür.
                returnTask?.cancel()
                returnTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.35)) { proxy.scrollTo("end", anchor: .bottom) }
                }
            })
        }
    }

    /// Kaydırılabilirken üst ve alt kenarda ince solma.
    private var fadeMask: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(scrolls ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
            Color.black
            LinearGradient(colors: [.black, .black.opacity(scrolls ? 0 : 1)], startPoint: .top, endPoint: .bottom).frame(height: 14)
        }
    }

    @ViewBuilder private var content: some View {
        switch card {
        case let .phone(title, bubbles): chat(title: title, bubbles: bubbles)
        case let .map(title, body, icons): map(title: title, body: body, icons: icons)
        case let .line(kind, text, icons): line(kind: kind, text: text, icons: icons)
        }
    }

    /// Harita görev kartı: üstte kırmızı-beyaz şerit, başlık kalın, son satır (hedef) soluk.
    private func map(title: String, body: [String], icons: [LinkIcon]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) { Color(rgb: 0xE30A17); Color.white }.frame(height: 4).padding(.horizontal, -16).padding(.bottom, 6)
            IconText.text(title, icons: icons)
                .font(typeface.font(size: size + 1, weight: .bold)).tracking((size + 1) * 0.02)
                .foregroundStyle(Self.ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(body.enumerated()), id: \.offset) { i, text in
                IconText.text(text, icons: icons)
                    .font(typeface.font(size: size))
                    .foregroundStyle(Self.ink.opacity(i == body.count - 1 && body.count > 1 ? 0.7 : 1))
                    .lineSpacing(size * 0.18)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Oyundaki telefon: kişi adı ortada kalın, gelen koyu gri, giden beyaz balon; yukarıdan aşağı (en yeni altta).
    private func chat(title _: String?, bubbles: [MobileCard.Bubble]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Başlık kaydırılan içerikte değil, kutunun üstünde sabit (CardBox).
            ForEach(Array(bubbles.enumerated()), id: \.offset) { _, b in
                IconText.text(b.text, icons: b.icons)
                    .font(SubtitleTypeface.modern.font(size: size))
                    .foregroundStyle(b.outgoing ? Color(rgb: 0x1C1C1E) : .white)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(b.outgoing ? Color.white : Color(rgb: 0x2C2C30)))
                    .frame(maxWidth: .infinity, alignment: b.outgoing ? .trailing : .leading)
                    .padding(b.outgoing ? .leading : .trailing, 56)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    /// Mesaj / arama kartı: başta soluk simge, metin.
    private func line(kind: GameReading.ScreenElement.Kind, text: String, icons: [LinkIcon]) -> some View {
        HStack(spacing: 10) {
            Image(systemName: kind == .callCard ? "phone.fill" : "message.fill")
                .font(.system(size: size * 0.9, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
            IconText.text(text, icons: icons).font(typeface.font(size: size)).foregroundStyle(Self.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HeaderKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct HeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Görev şeridi / köşe / ipucu: altyazının hemen üstünde, TV'deki sade (plain) satır gibi.
struct MobileHintsView: View {
    let hints: [MobileHint]
    var scale: Double = 1
    var typeface: SubtitleTypeface = .modern
    /// Altyazının yazı boyu; görev satırı bunun ~%68'i (en az 20 pt), kalın.
    var subtitleSize: CGFloat = 36

    static func size(subtitleSize: CGFloat) -> CGFloat { max(20, (subtitleSize * 0.68).rounded()) }

    var body: some View {
        VStack(spacing: 6) {
            ForEach(hints) { h in
                IconText.text(h.text, icons: h.icons)
                    .font(typeface.font(size: Self.size(subtitleSize: subtitleSize), weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.92)))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: hints)
    }
}
