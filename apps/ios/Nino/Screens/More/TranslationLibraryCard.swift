// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Çeviri ayarlarının başındaki kart (Ayarlar'ın koyu kartı): Nino kütüphanesi etkin, altında kütüphanedeki oyunlar.
struct TranslationLibraryCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        SettingsCard {
            HStack(spacing: 12) {
                BotFace(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("settings.library.active")).font(SettingsStyle.headline)
                    SettingsHint(L("settings.library.detail"))
                }
                Spacer(minLength: 0)
            }
            if !model.packs.packs.isEmpty {
                SettingsHint(L("settings.library.games"))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.packs.packs) { pack in
                        Label { Text(verbatim: pack.title).lineLimit(1) } icon: {
                            Image(systemName: "gamecontroller.fill").foregroundStyle(SettingsStyle.accentText)
                        }
                        .font(.system(size: 15))
                    }
                }
            }
        }
        .task { if model.packs.packs.isEmpty { await model.loadPacks() } }
    }
}
