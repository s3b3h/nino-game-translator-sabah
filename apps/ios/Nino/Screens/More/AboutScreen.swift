// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

enum AppInfo {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }
    static let privacyURL = URL(string: "https://github.com/yunusdemirbag/nino-game-translator#gizlilik")!
    static let helpURL = URL(string: "https://github.com/yunusdemirbag/nino-game-translator/issues")!
    static let sourceURL = URL(string: "https://github.com/yunusdemirbag/nino-game-translator")!
    /// Lisansın istediği türetme bildirimi: depodaki NOTICE dosyasından okunur.
    static var derivationNotice: String? {
        guard let url = Bundle.main.url(forResource: "NOTICE", withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let paragraphs = text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        return paragraphs.first { $0.lowercased().contains("modified version") }?.replacingOccurrences(of: "\n", with: " ")
    }
}

/// Nino hakkında (Mac'teki Hakkında içeriği): logo ve sürüm, geliştirici ve destekçi, güncelleme denetimi,
/// bağlantılar (kaynak kod, gizlilik, yardım), lisans ve türetme bildirimi.
struct AboutScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var versionTaps = 0
    @State private var checking = false
    @State private var checkResult: String?

    var body: some View {
        SettingsPage(item: .about) {
            header
            SettingsCard {
                person(L("about.developer"), symbol: "hammer.fill", name: "Yunus Demirbağ")
                SettingsDivider(inset: 0)
                person(L("about.supporter"), symbol: "heart.fill", name: "M. Akif Demirbağ")
            }
            SettingsCard {
                Button {
                    Task {
                        checking = true
                        await model.refreshUpdateConfig(force: true)
                        checking = false
                        if let notice = model.updateState.notice {
                            checkResult = L("about.update.available", notice.latest)
                        } else {
                            checkResult = L("about.update.upToDate")
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if checking { ProgressView().tint(SettingsStyle.text) }
                        Text(L("about.update.check"))
                    }
                }
                .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
                .disabled(checking)
                if let checkResult { SettingsHint(checkResult) }
            }
            SettingsListCard {
                link("chevron.left.forwardslash.chevron.right", L("about.source"), AppInfo.sourceURL)
                SettingsDivider()
                link("hand.raised", L("settings.privacy"), AppInfo.privacyURL)
                SettingsDivider()
                link("questionmark.circle", L("settings.help"), AppInfo.helpURL)
            }
            SettingsHint(L("about.license"))
            if let notice = AppInfo.derivationNotice { SettingsHint(notice) }
            Text(verbatim: "Nino © 2026 Yunus Demirbağ · AGPL-3.0")
                .font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
                .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            NinoLogo(size: 80)
                .shadow(color: SettingsStyle.accent.opacity(0.35), radius: 18)
            Text(verbatim: "Nino Game Translator").font(.system(size: 24, weight: .bold, design: .rounded))
            Text(verbatim: AppInfo.build.isEmpty ? AppInfo.version : "\(AppInfo.version) (\(AppInfo.build))")
                .font(SettingsStyle.caption.monospacedDigit()).foregroundStyle(SettingsStyle.secondary)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .contentShape(Rectangle())
                .onTapGesture {
                    // Gerçek cihazda güncelleme denemesi: 7 dokunuşta sırayla isteğe bağlı → zorunlu → kapalı.
                    versionTaps += 1
                    guard versionTaps >= 7 else { return }
                    versionTaps = 0
                    model.updateTestMode = switch model.updateTestMode {
                    case nil: "optional"
                    case "optional": "required"
                    default: nil
                    }
                    model.updateCardDismissed = false
                }
        }
        .frame(maxWidth: .infinity)
    }

    private func person(_ role: String, symbol: String, name: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(SettingsStyle.accentText).frame(width: 24)
            Text(role).foregroundStyle(SettingsStyle.secondary)
            Spacer(minLength: 8)
            Text(verbatim: name).font(SettingsStyle.headline)
        }
    }

    private func link(_ symbol: String, _ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                SettingsIcon(symbol: symbol, color: SettingsItem.about.color)
                Text(title).foregroundStyle(SettingsStyle.text)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(SettingsStyle.secondary.opacity(0.7))
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: SettingsStyle.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowPressStyle())
    }
}
