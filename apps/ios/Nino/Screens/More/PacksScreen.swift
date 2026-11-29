// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Oyun paketleri: hazır Türkçe çeviriler; oyun başına açılıp kapanır.
struct PacksScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var updating = false

    var body: some View {
        DarkPage(L("settings.packs")) {
            DarkTag(text: L("engine.price.free"), color: SettingsStyle.success, fill: SettingsStyle.success.opacity(0.14))
        } content: {
            SettingsHint(L("packs.auto.note"))
            SettingsCard {
                if !Languages.isTurkish(model.settings.targetLanguage) {
                    SettingsHint(L("packs.turkishonly"))
                }
                Toggle(isOn: $model.settings.gamePacks) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("settings.packs.toggle")).font(SettingsStyle.headline)
                        SettingsHint(summary)
                    }
                }
                .tint(SettingsStyle.accent)
            }
            if !packs.isEmpty {
                SettingsHint(L("packs.toggle.hint"))
                BentoGrid {
                    ForEach(packs) { pack in packTile(pack) }
                }
            }
            SettingsCard {
                HStack(spacing: 12) {
                    SettingsIcon(symbol: "arrow.down.circle", color: SettingsItem.updates.color)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("packs.comingsoon")).font(SettingsStyle.headline)
                        SettingsHint(L("packs.updates.detail"))
                    }
                }
            }
        } footer: {
            Button {
                updating = true
                Task {
                    await model.updatePacksNow()
                    updating = false
                }
            } label: {
                HStack(spacing: 8) {
                    if updating { ProgressView().tint(SettingsStyle.text) }
                    Text(L("packs.updateNow"))
                }
            }
            .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
            .disabled(updating || NinoServer.base == nil)
        }
        .task { if model.packs.packs.isEmpty { await model.loadPacks() } }
    }

    private var packs: [GamePack] {
        #if DEBUG
        // Ekran denemesi: NINO_SCREENSHOT_PACKS=1 ile paket inmemişken örnek karolar görünür.
        if model.packs.packs.isEmpty, ProcessInfo.processInfo.environment["NINO_SCREENSHOT_PACKS"] != nil {
            return [GamePack(id: "a", title: "Ghost of Tsushima", lineCount: 41200),
                    GamePack(id: "b", title: "Uncharted", lineCount: 18750),
                    GamePack(id: "c", title: "The Last of Us Part II", lineCount: 26400),
                    GamePack(id: "d", title: "Horizon Zero Dawn", lineCount: 640)]
        }
        #endif
        return model.packs.packs
    }

    private var summary: String {
        let lines = model.packs.totalLines
        let lineText = lines >= 1000 ? L("packs.count.klines", lines / 1000) : L("packs.count.lines", lines)
        return [L("packs.count.games", model.packs.packs.count), lineText, L("packs.offline")].joined(separator: " · ")
    }

    private func packTile(_ pack: GamePack) -> some View {
        let off = model.disabledPacks.contains(pack.id)
        let playing = model.isRunning && model.playingPack == pack.title
        let lines = pack.lineCount >= 1000 ? L("packs.count.klines", pack.lineCount / 1000) : L("packs.count.lines", pack.lineCount)
        let shape = RoundedRectangle(cornerRadius: SettingsStyle.cardRadius, style: .continuous)
        return Button { model.togglePack(pack.id) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    Text(pack.monogram)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [SettingsStyle.accent, SettingsStyle.deepNavy],
                                                 startPoint: .top, endPoint: .bottom)))
                    Spacer(minLength: 0)
                    if playing {
                        HStack(spacing: 6) {
                            Circle().fill(SettingsStyle.success).frame(width: 8, height: 8)
                            Text(L("home.nowplaying")).font(SettingsStyle.caption).lineLimit(1)
                        }
                        .foregroundStyle(SettingsStyle.success)
                    } else if off {
                        DarkTag(text: L("common.off"))
                    }
                }
                Spacer(minLength: 8)
                Text(verbatim: pack.title).font(SettingsStyle.headline).lineLimit(2)
                Text(lines).font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(14)
            .settingsGlass()
            .overlay(shape.strokeBorder(SettingsStyle.accent, lineWidth: playing ? 1.5 : 0).allowsHitTesting(false))
            .opacity(off || !model.settings.gamePacks ? 0.5 : 1)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .foregroundStyle(SettingsStyle.text)
        .accessibilityValue(Text(off ? L("common.off") : L("common.on")))
    }
}
