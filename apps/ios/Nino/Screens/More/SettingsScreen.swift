// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Ayarlar: Mac'teki Ayarlar penceresiyle aynı gruplar ve sıra. Her satır kendi sayfasını açar; Nino'ya Sor ve
/// Hata Bildir sayfa (sheet) olarak açılır. Tarif: Mac › SettingsView (SettingsSection.groups).
struct SettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @Binding var path: [Route]
    @State private var askNino = false
    @State private var report = false

    var body: some View {
        SettingsPage {
            VStack(spacing: 24) {
                ForEach(Array(SettingsItem.groups.enumerated()), id: \.offset) { _, group in
                    SettingsListCard {
                        ForEach(Array(group.enumerated()), id: \.element) { index, item in
                            if index > 0 { SettingsDivider() }
                            SettingsNavRow(symbol: item.symbol, color: item.color, title: item.title) { open(item) }
                        }
                    }
                }
            }
            .padding(.top, 4)
        }
        .sheet(isPresented: $askNino) { AskNinoSheet().preferredColorScheme(.dark).withAppModel() }
        .sheet(isPresented: $report) { ReportProblemSheet().preferredColorScheme(.dark).withAppModel() }
    }

    private func open(_ item: SettingsItem) {
        switch item {
        case .askNino: askNino = true
        case .report: report = true
        default: if let route = item.route { path.append(route) }
        }
    }
}

/// 2×2 altyazı yazı tipi seçimi; her ad kendi yazı tipiyle.
struct FontGrid: View {
    @Binding var selection: SubtitleTypeface

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
            ForEach(SubtitleTypeface.allCases, id: \.self) { face in
                let selected = face == selection
                Button { selection = face } label: {
                    Text(face.title)
                        .font(face.font(size: 16))
                        .foregroundStyle(selected ? DS.Palette.text : DS.Palette.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background { if selected { SelectedChip() } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.surface2))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// PS5 görüntüsü üstünde altyazının okunacağı bölge; sürüklenerek taşınır, köşesinden boyutlanır.
struct RegionEditor: View {
    @Binding var region: CropRegion
    var frame: CGImage?
    @State private var start: CropRegion?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let r = region
            ZStack(alignment: .topLeading) {
                if let frame {
                    Image(decorative: frame, scale: 1).resizable().frame(width: w, height: h)
                } else {
                    RoundedRectangle(cornerRadius: 10).fill(SettingsStyle.surface2)
                    Text(L("home.preview.empty"))
                        .font(DS.Font.caption).foregroundStyle(SettingsStyle.secondary)
                        .multilineTextAlignment(.center).padding(12)
                        .frame(width: w, height: h)
                }
                Rectangle()
                    .fill(DS.Palette.accent.opacity(0.14))
                    .overlay(Rectangle().strokeBorder(DS.Palette.accent, lineWidth: 2))
                    .frame(width: (r.right - r.left) * w, height: (r.bottom - r.top) * h)
                    .offset(x: r.left * w, y: r.top * h)
                    .gesture(DragGesture(minimumDistance: 1).onChanged { v in
                        let s = start ?? region
                        start = s
                        let dx = v.translation.width / w, dy = v.translation.height / h
                        let width = s.right - s.left, height = s.bottom - s.top
                        let left = min(max(0, s.left + dx), 1 - width), top = min(max(0, s.top + dy), 1 - height)
                        region = CropRegion(top: top, bottom: top + height, left: left, right: left + width)
                    }.onEnded { _ in start = nil })
                    .accessibilityLabel(Text(L("settings.region")))
                Rectangle()
                    .fill(DS.Palette.accent)
                    .frame(width: 14, height: 14)
                    .offset(x: r.right * w - 14, y: r.bottom * h - 14)
                    .gesture(DragGesture(minimumDistance: 1).onChanged { v in
                        let s = start ?? region
                        start = s
                        var n = s
                        n.right = s.right + v.translation.width / w
                        n.bottom = s.bottom + v.translation.height / h
                        region = n.clamped()
                    }.onEnded { _ in start = nil })
                    .accessibilityHidden(true)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: Cihaz bilgileri

@MainActor
struct DeviceInfo {
    static func rows(_ model: AppModel) -> [(id: String, label: String, value: String)] {
        var rows: [(String, String, String)] = []
        let build = AppInfo.build
        rows.append(("app", L("diag.appversion"), build.isEmpty ? AppInfo.version : "\(AppInfo.version) (\(build))"))
        rows.append(("device", L("diag.devicemodel"), modelCode()))
        let v = ProcessInfo.processInfo.operatingSystemVersion
        rows.append(("system", L("diag.os"), "iOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")))
        if let tv = model.tv, model.hasPairedTV { rows.append(("tv", "TV", tv.brandName)) }
        if model.isXbox, let x = model.xboxConsole {
            rows.append(("console", L("devices.console"), x.model.isEmpty ? "Xbox" : "Xbox · \(x.model)"))
        } else if model.console != nil {
            rows.append(("console", L("devices.console"), "PS5 · Remote Play"))
        }
        if model.isRunning { rows.append(("status", L("diag.status.current"), model.consoleStatusText)) }
        if let game = model.currentGameID { rows.append(("game", L("diag.game"), game)) }
        return rows.map { ($0.0, $0.1, clean($0.2)) }.filter { !$0.2.isEmpty }
    }

    static func summary(_ model: AppModel) -> String {
        String(rows(model).map { "\($0.id): \($0.value)" }.joined(separator: " | ").prefix(600))
    }

    private static func clean(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "|", with: "/")
        t = t.replacingOccurrences(of: #"\b\d{1,3}(\.\d{1,3}){3}(:\d+)?\b"#, with: "(adres)", options: .regularExpression)
        return t
    }

    static func modelCode() -> String {
        if let sim = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return sim }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
