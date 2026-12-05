// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// "Bu oyun kütüphanede yok" (Mac `HomeKeySuggestion`): çeviri sürerken kütüphanede olmayan bir oyun tanındıysa ve
/// çevrimiçi motor anahtarı yoksa küçük, kapatılabilir kart. Dokununca Ayarlar › Çeviri'de API anahtarı girişi açılır;
/// kapatılınca o oyunda bir daha çıkmaz. Kural: `LibraryWarning.game`.
struct LibraryWarningCard: View {
    @EnvironmentObject private var model: AppModel
    let game: LibraryWarning.Game
    let onOpen: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onOpen) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(HomeStyle.accent)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("library.warning.title"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(HomeStyle.text)
                        Text(L("library.warning.detail", game.name))
                            .font(.system(size: 13))
                            .foregroundStyle(HomeStyle.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("libraryWarning")
            Button {
                withAnimation(.easeOut(duration: 0.2)) { model.dismissLibraryWarning(gameID: game.id) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(HomeStyle.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("common.close")))
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(HomeStyle.glass))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(HomeStyle.edge, lineWidth: 1))
    }
}
