// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI

/// Oyun odası tabelası: TV'nin üstünde, soldan sağa pembe → mor → mavi renk geçişli, ışıltılı tek satır.
/// Tuval biriminde çizilir (salonla birlikte ölçeklenir). Fiş takılıyken tam parlak, çıkıkken soluk (koyu %35, açık %60) ve ışımasız.
struct RoomSignView: View {
    let content: RoomSign.Content
    let lit: Bool
    /// Tabelanın sığacağı kutu (tuval birimi).
    let box: CGRect
    /// TV çerçevesinin eni (yazı boyu buna göre).
    let tvWidth: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    /// Açık görünüm (açık duvar): tonlar koyulaşır, ışıma koyu tonla görünür olur, soluk hâl daha belirgin.
    /// Koyu görünüm örnekteki değerlerle birebir aynı kalır.
    private var light: Bool { scheme == .light }

    var body: some View {
        let size = RoomSignStyle.fontSize(for: content, box: box.size, tvWidth: tvWidth)
        let glow = size / RoomSignStyle.referenceSize
        let shear = content.arabic ? 0 : RoomSignStyle.shear(for: size)
        Text(verbatim: content.string)
            .font(Font(RoomSignStyle.font(for: content, size: size)))
            .tracking(content.arabic ? 0 : size * RoomSignStyle.tracking)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(LinearGradient(stops: light ? RoomSignStyle.lightGradient : RoomSignStyle.gradient,
                                            startPoint: .leading, endPoint: .trailing))
            .shadow(color: (light ? RoomSignStyle.lightPinkGlow : RoomSignStyle.pinkGlow).opacity(lit ? 1 : 0),
                    radius: (light ? 4 : 6) * glow)
            .shadow(color: (light ? RoomSignStyle.lightBlueGlow : RoomSignStyle.blueGlow).opacity(lit ? 1 : 0),
                    radius: (light ? 10 : 15) * glow)
            .frame(width: box.width, height: box.height, alignment: .bottom)
            .transformEffect(CGAffineTransform(a: 1, b: 0, c: -shear, d: 1, tx: shear * box.height / 2, ty: 0))
            .opacity(lit ? 1 : (light ? RoomSignStyle.lightUnlitOpacity : RoomSignStyle.unlitOpacity))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: lit)
            .offset(x: box.minX, y: box.minY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Tabelanın yazı tipi, renkleri ve boyu (örnek CSS'ten: secenekler.html 3. tarz, arapca.html Kufi).
enum RoomSignStyle {
    /// Örnekteki yazı boyu (px); ışıma yarıçapları buna göre ölçeklenir.
    static let referenceSize: CGFloat = 78
    /// CSS letter-spacing 3px / 78px.
    static let tracking: CGFloat = 3.0 / 78.0
    /// Yazının TV genişliğine oranı (hedef).
    static let widthShare: CGFloat = 0.40
    /// Kısa adlar bundan büyük yazılmaz (tuval birimi).
    static let maxSize: CGFloat = 66
    /// Uzun adda yazı en çok bu kadar küçülür; sonra kutu genişliğine (TV'nin %80'i) kadar uzar.
    static let minShrink: CGFloat = 0.72
    static let unlitOpacity: Double = 0.35

    static let gradient: [Gradient.Stop] = [
        .init(color: Color(red: 1.0, green: 0x6a / 255.0, blue: 0xd5 / 255.0), location: 0),
        .init(color: Color(red: 0xc7 / 255.0, green: 0x74 / 255.0, blue: 1.0), location: 0.45),
        .init(color: Color(red: 0x45 / 255.0, green: 0xc2 / 255.0, blue: 1.0), location: 1),
    ]
    static let pinkGlow = Color(red: 1.0, green: 90 / 255.0, blue: 210 / 255.0).opacity(0.55)
    static let blueGlow = Color(red: 80 / 255.0, green: 170 / 255.0, blue: 1.0).opacity(0.45)

    // Açık görünüm: aynı pembe → mor → mavi ailesinin koyu tonları (açık duvarda okunur kontrast).
    static let lightUnlitOpacity: Double = 0.60
    static let lightGradient: [Gradient.Stop] = [
        .init(color: Color(red: 0xd0 / 255.0, green: 0x1c / 255.0, blue: 0x9a / 255.0), location: 0),
        .init(color: Color(red: 0x84 / 255.0, green: 0x2e / 255.0, blue: 0xd8 / 255.0), location: 0.45),
        .init(color: Color(red: 0x10 / 255.0, green: 0x6e / 255.0, blue: 0xd0 / 255.0), location: 1),
    ]
    static let lightPinkGlow = Color(red: 0xe0 / 255.0, green: 0x2a / 255.0, blue: 0xb0 / 255.0).opacity(0.65)
    static let lightBlueGlow = Color(red: 0x20 / 255.0, green: 0x80 / 255.0, blue: 0xf0 / 255.0).opacity(0.55)

    // MARK: Yazı tipi

    /// Latin: DIN Condensed Bold (sistemde); yoksa Avenir Next Condensed Heavy Italic; o da yoksa kalın sistem yazısı.
    static let latinFonts = ["DINCondensed-Bold", "AvenirNextCondensed-HeavyItalic"]
    /// Arapça: Diwan Kufi (macOS'ta isteğe bağlı olabilir); yoksa Geeza Pro kalın. Hiçbir yazı tipi indirilmez.
    static let arabicFonts = ["DiwanKufi", "GeezaPro-Bold"]

    /// Listeden yüklü ilk yazı tipinin adı; hiçbiri yoksa nil (sistem yazısı).
    static func resolvedName(arabic: Bool, isAvailable: (String) -> Bool = { NSFont(name: $0, size: 12) != nil }) -> String? {
        (arabic ? arabicFonts : latinFonts).first(where: isAvailable)
    }

    static func font(for content: RoomSign.Content, size: CGFloat) -> NSFont {
        if let name = resolvedName(arabic: content.arabic), let font = NSFont(name: name, size: size) { return font }
        return NSFont.systemFont(ofSize: size, weight: content.arabic ? .bold : .heavy)
    }

    /// Eğiklik (italik): DIN Condensed'in italiği yok, CSS'teki gibi yazı yatırılır (~11°). Gerçek italik yedekte 0.
    static func shear(for size: CGFloat) -> CGFloat {
        resolvedName(arabic: false) == "AvenirNextCondensed-HeavyItalic" ? 0 : 0.2
    }

    // MARK: Boy

    /// Yazının 1 birimlik boyda eni ve satır yüksekliği.
    static func unitMetrics(for content: RoomSign.Content) -> (width: CGFloat, height: CGFloat) {
        let probe: CGFloat = 100
        let font = font(for: content, size: probe)
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if !content.arabic { attributes[.kern] = probe * tracking }
        let width = NSAttributedString(string: content.string, attributes: attributes).size().width
        let height = font.ascender - font.descender
        return (width / probe, height / probe)
    }

    /// Yazı boyu (tuval birimi): eni TV'nin ~%40'ı; kısa adda en çok `maxSize`, uzun adda en çok %28 küçülür,
    /// sonra kutuya sığar; boyu kutunun yüksekliğini aşmaz.
    static func fontSize(for content: RoomSign.Content, box: CGSize, tvWidth: CGFloat) -> CGFloat {
        let unit = unitMetrics(for: content)
        guard unit.width > 0, unit.height > 0 else { return 0 }
        let byHeight = box.height / unit.height
        let base = min(maxSize, byHeight)
        var size = base
        let target = tvWidth * widthShare
        if size * unit.width > target { size = max(target / unit.width, base * minShrink) }
        let slant = content.arabic ? 0 : shear(for: size) * box.height
        size = min(size, (box.width - slant) / unit.width)
        return size
    }
}
