// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Çeviri ayarlarının başındaki kart (Ayarlar'ın koyu kartı): Nino kütüphanesi etkin, altında kütüphanedeki oyunlar.
/// Liste ana ekrandaki "Bu oyun kütüphanede yok" uyarısıyla aynı kaynaktan gelir (`AppModel.libraryPacks`): burada
/// görünen oyun uyarıyı açmaz.
struct TranslationLibraryCard: View {
    @EnvironmentObject private var model: AppModel

    private var games: [GamePack] { model.libraryPacks }

    var body: some View {
        SettingsCard {
            HStack(spacing: 12) {
                BotFace(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("settings.library.active")).font(SettingsStyle.headline)
                    // Liste varsa "Aşağıdaki oyunlar…", yoksa genel not (aynı anlam, listeye atıf yok).
                    SettingsHint(L(games.isEmpty ? "settings.apikey.note" : "settings.library.detail"))
                }
                Spacer(minLength: 0)
            }
            if !games.isEmpty {
                SettingsHint(L("settings.library.games"))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(games) { pack in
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
