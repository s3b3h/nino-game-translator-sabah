// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Ayarlar › Bağlantı (Mac'teki Bağlantı + Televizyon bölümünün telefon hâli).
/// Sıra: konsol ve altyazının yeri, Televizyon kartı, Xbox kartı (yalnız Xbox seçiliyken).
struct ConnectionScreen: View {
    @EnvironmentObject private var model: AppModel
    @Binding var path: [Route]

    var body: some View {
        SettingsPage(item: .connection) {
            consoleCard
            tvCard
            if model.isXbox { xboxCard }
        }
    }

    // MARK: Konsol ve altyazının yeri

    private var consoleCard: some View {
        SettingsListCard {
            SettingsNavRow(symbol: "gamecontroller.fill", color: SettingsItem.connection.color, title: L("devices.console"),
                           detail: model.isXbox ? "Xbox (Beta)" : "PlayStation 5") { path.append(.platform) }
            SettingsDivider()
            SettingsNavRow(symbol: "cable.connector", color: SettingsItem.connection.color,
                           title: model.isXbox ? L("settings.xbox") : L("settings.ps5"),
                           detail: model.isXbox ? model.xboxConsole?.name : model.console?.name) { path.append(.ps5) }
            if !model.isXbox {
                SettingsDivider()
                SettingsNavRow(symbol: "person.2.fill", color: Color(red: 0.36, green: 0.30, blue: 0.95), title: L("settings.psn"),
                               detail: model.accountID == nil ? L("devices.status.notsetup") : L("signin.status.done")) {
                    path.append(.psn)
                }
            }
            SettingsDivider()
            SettingsNavRow(symbol: "rectangle.bottomthird.inset.filled", color: SettingsItem.output.color,
                           title: L("settings.target"), detail: targetDetail) { path.append(.target) }
            SettingsDivider(inset: 16)
            SettingsToggleRow(title: L("settings.notify.drop"), isOn: Binding(get: { model.notifyDisconnect }, set: { on in
                model.notifyDisconnect = on
                if on { ConnectionAlert.requestPermission() }
            }))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private var targetDetail: String {
        if model.settings.output.showsOnPhone { return L("devices.thisphone") }
        if let tv = model.tv, model.hasPairedTV { return tv.name.isEmpty ? "TV" : tv.name }
        return L("devices.status.notsetup")
    }

    // MARK: Televizyon

    private var tvCard: some View {
        SettingsCard(L("connection.tv.header")) {
            if let tv = model.tv, model.hasPairedTV {
                HStack(spacing: 10) {
                    Circle().fill(model.tvConnected ? SettingsStyle.success : SettingsStyle.warning).frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: tv.name.isEmpty ? "TV" : tv.name).font(SettingsStyle.headline).lineLimit(1)
                        Text(verbatim: tv.brandName).font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(model.tvConnected ? L("status.connected") : L("connection.tv.waiting"))
                        .font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
                        .multilineTextAlignment(.trailing)
                }
                if let offer = model.tvUpdateOffer {
                    TVUpdateBanner(offer: offer, unsupported: model.tvBelowMinimum) { path.append(.tvUpdate) }
                }
                if tv.brand == .androidTV {
                    // TCL gibi bazı Google TV'lerde PS5 görüntüsü uygulamanın içinde siyah gelir: o zaman altyazı
                    // TV'nin kendi HDMI ekranının üstüne katman olarak çizilir.
                    SettingsDivider(inset: 0)
                    SettingsToggleRow(title: L("settings.overlaymode"), detail: L("settings.overlaymode.detail"),
                                      isOn: Binding(get: { model.settings.style.displayMode == "overlay" },
                                                    set: { model.settings.style.displayMode = $0 ? "overlay" : "inApp" }))
                }
            } else {
                SettingsHint(L("connection.tv.none"))
            }
            Button { path.append(.tvInstall) } label: {
                Label(L("tv.install.fromphone"), systemImage: "arrow.down.app")
            }
            .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
        }
    }

    // MARK: Xbox

    private var xboxCard: some View {
        SettingsCard("Xbox") {
            SettingsToggleRow(title: L("xbox.audio.toggle"), detail: L("xbox.audio.detail"), isOn: $model.settings.xboxAudioOnDevice)
            SettingsDivider(inset: 0)
            SettingsToggleRow(title: L("xbox.lowres.toggle"), detail: L("xbox.lowres.detail"), isOn: $model.settings.xboxLowResolution)
        }
    }
}
