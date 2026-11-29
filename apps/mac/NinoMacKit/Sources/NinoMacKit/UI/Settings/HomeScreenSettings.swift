// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI

// Ayarlar › Ana ekran: oyun odası tabelası anahtarı ve oda adı. Değişiklik ana ekrana hemen yansır.

struct HomeScreenSettings: View {
    let state: AppState
    @Environment(\.locale) private var locale

    var body: some View {
        NinoCard {
            NinoToggleRow(SettingsText.string("settings.room.sign", locale), isOn: signBinding)
            SettingsSmallHeader(text: SettingsText.string("settings.room.name", locale))
            SettingsField(placeholder: SettingsText.string("settings.room.name", locale), text: nameBinding)
            if state.settings.roomSign {
                RoomSignPreview(name: state.settings.roomName)
            }
        }
    }

    /// Açılırken ad boşsa hesap adının ilk sözcüğü önerilir.
    private var signBinding: Binding<Bool> {
        Binding(get: { state.settings.roomSign }, set: { on in
            if on, RoomSign.clean(state.settings.roomName).isEmpty {
                state.settings.roomName = RoomSign.defaultName(fullUserName: NSFullUserName(), shortUserName: NSUserName())
            }
            state.settings.roomSign = on
        })
    }

    private var nameBinding: Binding<String> {
        Binding(get: { state.settings.roomName }, set: { state.settings.roomName = RoomSign.limit($0) })
    }
}
