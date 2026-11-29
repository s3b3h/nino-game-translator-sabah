// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Fiş balonunun metni. Mac'te balon kullanıldıktan sonra soluklaşır ve fare prize gelince yeniden belirir; dokunmatik
/// ekranda fare olmadığından iOS'ta balon hep görünür.
enum PlugHint {
    /// İlk uyan (Mac `hintKey`): açıkken fişi çekmeye, başlatılabiliyorken takmaya çağırır; başlatılamıyorsa önce
    /// neyin bağlanacağını söyler (konsol, sonra TV).
    static func key(active: Bool, canStart: Bool, consolePaired: Bool, xbox: Bool) -> String {
        if active { return "home.plug.out" }
        if canStart { return "home.plug.in" }
        if !consolePaired { return xbox ? "home.plug.xboxFirst" : "home.plug.pairFirst" }
        return "home.plug.tvFirst"
    }
}

/// Fiş balonu: tek kısa satırlık küçük koyu cam balon (Mac'teki gibi) ve fişi gösteren ok. Sahne hep soldan sağa çizilir; balonun yazısı
/// arayüz dilinin yönünde yazılır.
struct PlugHintBubble: View {
    let text: String
    /// Ok yönü: iPad'de balon prizin üstünde (ok aşağı), telefonda sahnenin altında (ok yukarı, fişe).
    var arrowUp = false
    var showsArrow = true
    var direction: LayoutDirection = .leftToRight

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if showsArrow, arrowUp { arrow("arrow.up") }
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(HomeStyle.text.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(HomeStyle.edge, lineWidth: 1))
                .environment(\.layoutDirection, direction)
            if showsArrow, !arrowUp { arrow("arrow.down") }
        }
        .accessibilityHidden(true)
    }

    private func arrow(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(HomeStyle.accent)
            .frame(width: 18, height: 18)
    }
}

/// Mac'teki yerleşim: ok ucu prizin hemen üstünde, balon TV'nin sağ kenarı ile sahnenin sağ kenarı arasında.
/// Telefonda bu boşluk ~70 pt kalır; yalnız iPad'de kullanılır.
enum PlugHintPlacement {
    /// Sahne genişliğinde balon kutusu ve ok ucu (sahnenin noktalarıyla).
    static func box(geometry g: SceneGeometry, width: CGFloat, maxWidth: CGFloat = 220) -> (box: CGRect, tip: CGPoint) {
        let s = width / SceneGeometry.width
        let socket = CGPoint(x: g.socket.x * s, y: g.socket.y * s)
        let tip = CGPoint(x: socket.x, y: socket.y - 54 * s)
        let bottom = tip.y - 20
        let left = max(4, g.frame.maxX * s + 10)
        let right = min(width - 4, max(socket.x + 70 * s + 24, left + 60))
        let w = max(60, min(maxWidth, right - left))
        let top = max(0, g.frame.minY * s)
        return (CGRect(x: right - w, y: top, width: w, height: max(0, bottom - top)), tip)
    }
}
