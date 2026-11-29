// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI
import UIKit

/// Geçmiş: çevrilen son 200 satır, en yenisi üstte.
struct HistoryScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var copied = false
    @State private var confirmClear = false

    var body: some View {
        DarkPage(L("settings.history")) {
            SettingsHint(L("history.limit", SubtitleHistory.limit))
            if entries.isEmpty {
                SettingsCard {
                    HStack(spacing: 12) {
                        SettingsIcon(symbol: "clock.arrow.circlepath", color: SettingsItem.about.color)
                        Text(L("history.empty")).foregroundStyle(SettingsStyle.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                SettingsListCard {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { i, entry in
                        if i > 0 { SettingsDivider(inset: 16) }
                        row(entry).padding(.horizontal, 16)
                    }
                }
            }
        } footer: {
            if !entries.isEmpty {
                HStack(spacing: DS.Space.gap) {
                    Button {
                        UIPasteboard.general.string = entries
                            .map { "\($0.translation)\n\($0.source)" }.joined(separator: "\n\n")
                        copied = true
                    } label: {
                        Label(copied ? L("common.copied") : L("common.copyall"), systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
                    Button { confirmClear = true } label: { Label(L("common.clear"), systemImage: "trash") }
                        .buttonStyle(SettingsButtonStyle(kind: .danger, fullWidth: true))
                }
            }
        }
        .confirmationDialog(L("history.clear.confirm"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(L("common.clear"), role: .destructive) { model.clearHistory() }
        } message: {
            Text(L("history.clear.note"))
        }
    }

    private var entries: [SubtitleHistory.Entry] {
        #if DEBUG
        // Ekran denemesi: NINO_SCREENSHOT_HISTORY=1 ile boş geçmiş yerine örnek satırlar görünür.
        if model.history.entries.isEmpty, ProcessInfo.processInfo.environment["NINO_SCREENSHOT_HISTORY"] != nil {
            return [
                .init(id: 3, date: Date(), source: "Where are you going?", translation: "Nereye gidiyorsun?", origin: .pack),
                .init(id: 2, date: Date().addingTimeInterval(-40), source: "Stay close to me.",
                      translation: "ابقَ قريبًا مني.", origin: .engine),
                .init(id: 1, date: Date().addingTimeInterval(-95), source: "We need to find shelter before nightfall.",
                      translation: "Hava kararmadan bir sığınak bulmalıyız.", origin: .engine),
            ]
        }
        #endif
        return model.history.entries
    }

    private func row(_ entry: SubtitleHistory.Entry) -> some View {
        let pack = entry.origin == .pack
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                Text(entry.date.formatted(date: .omitted, time: .standard))
                Text(verbatim: " · ")
                Text(pack ? L("packs.pack") : L("settings.engine")).foregroundStyle(pack ? SettingsStyle.accentText : SettingsStyle.secondary)
            }
            .font(SettingsStyle.caption.monospacedDigit())
            .foregroundStyle(SettingsStyle.secondary.opacity(0.8))
            Text(verbatim: TextDirection.prepared(entry.translation))
                .font(SettingsStyle.row)
                .foregroundStyle(SettingsStyle.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .subtitleDirection(for: entry.translation, fill: true)
            Text(verbatim: entry.source).font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .contextMenu {
            Button { UIPasteboard.general.string = "\(entry.translation)\n\(entry.source)" } label: {
                Label(L("common.copy"), systemImage: "doc.on.doc")
            }
        }
    }
}
