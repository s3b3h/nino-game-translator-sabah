// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI
import UIKit

// Ayarlar'ın bölüm sayfaları (Mac › Ayarlar bölümleriyle aynı adlar ve içerik, telefona göre tek sütun).

// MARK: PS5 oturum açma şifresi

struct PasscodeSettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var text = ""
    @State private var invalid = false

    var body: some View {
        SettingsPage(item: .passcode) {
            SettingsCard {
                SettingsHint(L("passcode.note"))
                HStack(spacing: 8) {
                    if model.hasLoginPasscode {
                        Label(L("passcode.saved"), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(SettingsStyle.success)
                        Spacer(minLength: 0)
                        Button(L("passcode.remove")) { model.removeLoginPasscode() }
                            .buttonStyle(SettingsButtonStyle(kind: .secondary))
                    } else {
                        SecureField(L("passcode.placeholder"), text: $text)
                            .keyboardType(.numberPad)
                            .modifier(SettingsFieldBackground())
                            .onChange(of: text) { _, new in
                                let d = AddressInput.digits(new, limit: 4)
                                if d != new { text = d }
                            }
                        Button(L("common.save")) {
                            invalid = !model.saveLoginPasscode(text)
                            if !invalid { text = "" }
                        }
                        .buttonStyle(SettingsButtonStyle(kind: .primary))
                        .disabled(text.isEmpty)
                    }
                }
                if invalid { SettingsHint(L("passcode.prompt")) }
            }
        }
    }
}

// MARK: Altyazının görünüşü

/// Mac'teki gibi canlı önizleme ve üç seçenek (yazı boyu, arka plan, konuşanın adı); altında deneme altyazısı ve
/// altyazının okunduğu bölge (Mac'te gizli "Altyazı bölgesi" bölümü).
struct AppearanceSettingsScreen: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        SettingsPage(item: .appearance) {
            preview
            styleCard
            Button(L("tv.test.send")) { model.sendTestSubtitle() }
                .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
            AreaCard()
        }
    }

    private var sample: String {
        let t = Languages.normalized(model.settings.targetLanguage)
        if t == "tr" { return "Dinliyor musun beni?" }
        return SampleLines.lines(for: t).first?.translation ?? "هل تستمع إليّ؟"
    }

    /// İngilizce satırın üstüne binerken arka plan en az %60 koyu kalır.
    private var covers: Bool { model.settings.style.placement == "cover" }

    /// Koyu oyun sahnesi üstünde seçili görünüşle bir satır.
    private var preview: some View {
        let size = (DS.isPad ? 36 : 26) * model.settings.style.scale
        let font = model.settings.style.font
        let shape = RoundedRectangle(cornerRadius: SettingsStyle.cardRadius, style: .continuous)
        return ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(rgb: 0x2B3A55), Color(rgb: 0x1A2234), Color(rgb: 0x0B0F18)],
                           startPoint: .top, endPoint: .bottom)
            Text(verbatim: TextDirection.prepared(sample))
                .font(font.font(size: size))
                .tracking(font.tracking(size: size))
                .foregroundStyle(model.settings.style.isYellow ? DS.Palette.subtitleYellow : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .subtitleTypesetting(for: sample)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(Double(model.settings.style.background) / 100)))
                .padding(.horizontal, 16)
                .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(shape)
        .overlay(shape.strokeBorder(SettingsStyle.glassEdge, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var styleCard: some View {
        let style = $model.settings.style
        return SettingsCard {
            SettingsToggleRow(title: L("gorunum.autoSize"), isOn: style.autoSize)
            SettingsSlider(title: L("gorunum.size"),
                           value: Binding(get: { Double(model.settings.style.fontSize) },
                                          set: { style.wrappedValue.fontSize = Int($0.rounded()) }),
                           range: 20...80, minLabel: L("gorunum.size.small"), maxLabel: L("gorunum.size.large"),
                           onEditingChanged: testWhileDragging)
            if model.settings.style.autoSize { SettingsHint(L("gorunum.autoSizeHint")) }
            SettingsDivider(inset: 0)
            SettingsSlider(title: L("gorunum.background"),
                           value: Binding(get: { Double(model.settings.style.background) },
                                          set: { style.wrappedValue.background = Int($0.rounded()) }),
                           range: covers ? 60...100 : 0...100,
                           minLabel: L(covers ? "gorunum.background.light" : "gorunum.background.none"),
                           maxLabel: L("gorunum.background.solid"),
                           onEditingChanged: testWhileDragging)
            SettingsDivider(inset: 0)
            VStack(alignment: .leading, spacing: 8) {
                Text(L("subtitle.textcolor"))
                SettingsSegment(options: [("white", L("subtitle.color.white")), ("yellow", L("subtitle.color.yellow"))],
                                selection: Binding(get: { model.settings.style.textColor },
                                                   set: { style.wrappedValue.textColor = $0; model.sendTestSubtitle() }))
            }
            SettingsDivider(inset: 0)
            // Eski iPhone uygulamasındaki "Altyazının TV'deki yeri" (kullanıcılar istedi): Üzerine seçilince arka plan
            // en az %60 koyu olur (İngilizce satır görünmesin; `SubtitleStyle` kuralı).
            VStack(alignment: .leading, spacing: 8) {
                Text(L("settings.tvposition"))
                SettingsSegment(options: [("cover", L("subtitle.layout.cover")), ("above", L("subtitle.layout.above")),
                                          ("below", L("subtitle.layout.below")), ("fixed", L("subtitle.position.fixed"))],
                                selection: Binding(get: { model.settings.style.placement },
                                                   set: { style.wrappedValue.setPlacement($0); model.sendTestSubtitle() }))
                SettingsHint(L("subtitle.layout.hint"))
            }
            SettingsDivider(inset: 0)
            SettingsToggleRow(title: L("settings.stack.lines"), detail: L("settings.stack.detail"), isOn: style.stackPrevious)
            SettingsDivider(inset: 0)
            SettingsToggleRow(title: L("gorunum.speaker"), detail: L("gorunum.speakerHint"), isOn: $model.settings.showSpeakerNames)
        }
    }

    private func testWhileDragging(_ editing: Bool) {
        if editing { model.sendTestSubtitle() }
    }
}

/// Altyazının okunacağı bölge: hazır seçimler, sürüklenebilir çerçeve, özel seçimde konum ve yükseklik.
private struct AreaCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        SettingsCard(L("settings.region")) {
            SettingsSegment(options: [(AreaPreset.bottom, L("region.bottom")), (.top, L("region.top")),
                                      (.full, L("subtitle.width.full")), (.custom, L("common.custom"))],
                            selection: Binding(get: { model.settings.areaPreset }, set: { model.settings.selectAreaPreset($0) }))
            RegionEditor(region: Binding(get: { model.settings.region }, set: { model.settings.setCustomRegion($0) }),
                         frame: model.lastFrame)
            if model.settings.areaPreset == .custom {
                let r = model.settings.region
                let height = r.bottom - r.top
                slider(L("subtitle.position.vertical"), value: r.top, range: 0...max(0.001, 1 - height)) { v in
                    var n = model.settings.region
                    n.top = v; n.bottom = v + height
                    model.settings.setCustomRegion(n.clamped())
                }
                slider(L("subtitle.height"), value: height, range: 0.05...1) { v in
                    var n = model.settings.region
                    n.bottom = min(1, n.top + v)
                    model.settings.setCustomRegion(n.clamped())
                }
            }
            SettingsHint(L("region.edit.hint"))
        }
    }

    private func slider(_ title: String, value: Double, range: ClosedRange<Double>, set: @escaping (Double) -> Void) -> some View {
        SettingsSlider(title: title, value: Binding(get: { value }, set: set), range: range,
                       valueText: Int((value * 100).rounded()).formatted(.percent.locale(Loc.locale).scale(1)))
            .font(SettingsStyle.caption)
    }
}

// MARK: Çeviri

/// Mac'teki sıra: kütüphane kartı, çeviri dili, kendi API anahtarın; altında Mac'in Paketler bölümündeki
/// seçenekler (oyun paketleri, ortak havuz) ve paket bildirimleri.
struct TranslationSettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @Binding var path: [Route]

    var body: some View {
        SettingsPage(item: .translation) {
            // Neyin çevrileceği: "Tümünü çevir" ikisini birden açar/kapatır (29 Kasım: telefon/görev çevirisini
            // kapatma seçeneği isteniyordu; yalnız altyazı ya da yalnız telefon isteyen diğerini kapatır).
            SettingsCard {
                SettingsToggleRow(title: L("settings.translate.all"), isOn: Binding(
                    get: { model.settings.translateSubtitles && model.settings.translateCorners },
                    set: { on in model.settings.translateSubtitles = on; model.settings.translateCorners = on }))
                SettingsDivider(inset: 0)
                SettingsToggleRow(title: L("settings.translate.subtitles"), isOn: $model.settings.translateSubtitles)
                SettingsToggleRow(title: L("settings.translate.gameScreen"), detail: L("settings.translate.gameScreen.detail"),
                                  isOn: $model.settings.translateCorners)
            }
            TranslationLibraryCard()
            SettingsCard {
                HStack {
                    Text(L("settings.language")).font(SettingsStyle.headline)
                    Spacer(minLength: 8)
                    SettingsLanguageMenu(selection: $model.settings.targetLanguage)
                }
                if !Languages.isTurkish(model.settings.targetLanguage) {
                    SettingsHint(L("settings.language.note"))
                }
            }
            EngineCard()
            SettingsListCard {
                SettingsNavRow(symbol: "shippingbox", color: Color(red: 0.98, green: 0.55, blue: 0.10),
                               title: L("settings.packs"),
                               detail: model.settings.gamePacks ? L("common.on") : L("common.off")) { path.append(.packs) }
                SettingsDivider(inset: 16)
                SettingsToggleRow(title: L("settings.pool.contribute"), detail: L("settings.pool.detail"),
                                  isOn: $model.settings.sharePool)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                SettingsDivider(inset: 16)
                SettingsToggleRow(title: L("settings.notifications"), detail: L("packs.updates"), isOn: $model.notifyPackUpdates)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                SettingsDivider(inset: 16)
                // Eski uygulamada vardı, 4.5.0'da satırı kaybolmuştu (kullanıcı bildirimi): değişmemiş görünen altyazı
                // alanı 20 yerine 2 karede bir yeniden okunur; gecikmeyi azaltır, işlemciyi biraz daha çok kullanır.
                SettingsToggleRow(title: L("settings.fastRead"), detail: L("settings.fastRead.detail"),
                                  isOn: $model.settings.fastSubtitleDetection)
                    .padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
    }
}

/// "Kendi API anahtarın": açılıp kapanan kart; ücretsiz (varsayılan), DeepL, Gemini, başka (OpenAI, Claude).
private struct EngineCard: View {
    @EnvironmentObject private var model: AppModel
    @State private var keyText = ""
    @State private var checking = false
    @State private var failed = false
    @State private var expanded = false
    @FocusState private var keyFocused: Bool

    private enum Choice: Hashable { case free, deepL, gemini, other }

    private var choice: Binding<Choice> {
        Binding(get: {
            guard model.settings.onlineTranslation else { return .free }
            switch model.settings.onlineEngine {
            case .deepL: return .deepL
            case .gemini: return .gemini
            default: return .other
            }
        }, set: { new in
            keyText = ""
            failed = false
            switch new {
            case .free: model.settings.onlineTranslation = false
            case .deepL: select(.deepL)
            case .gemini: select(.gemini)
            case .other: select(model.settings.onlineEngine == .claude ? .claude : .openAI)
            }
        })
    }

    private func select(_ e: TranslationEngine) {
        model.settings.onlineTranslation = true
        model.settings.onlineEngine = e
    }

    private var engine: TranslationEngine { model.settings.onlineEngine }
    private var saved: Bool { TranslationEngines.key(engine, store: model.store) != nil }

    var body: some View {
        SettingsCard {
            Button { withAnimation(.snappy) { expanded.toggle() } } label: {
                HStack {
                    Text(L("settings.apikey.title")).font(SettingsStyle.headline)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .foregroundStyle(SettingsStyle.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded { controls }
        }
        .onAppear(perform: openKeyEntryIfRequested)
    }

    /// Ana ekrandaki "Bu oyun kütüphanede yok" uyarısından gelindi: kart açılır, ücretsiz çeviri seçiliyse ve Gemini
    /// anahtarı kayıtlı değilse Gemini seçilir (kayıtlı bir anahtar kendiliğinden açılmaz), anahtar alanı odaklanır.
    private func openKeyEntryIfRequested() {
        guard model.keyEntryRequested else { return }
        model.keyEntryRequested = false
        expanded = true
        if !model.settings.onlineTranslation, TranslationEngines.key(.gemini, store: model.store) == nil {
            keyText = ""
            failed = false
            select(.gemini)
        }
        if model.settings.onlineTranslation, !saved {
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                keyFocused = true
            }
        }
    }

    @ViewBuilder private var controls: some View {
        SettingsHint(L("settings.apikey.note"))
        SettingsSegment(options: [(Choice.free, L("engine.price.free")), (.deepL, "DeepL"), (.gemini, "Gemini"), (.other, L("common.other"))],
                        selection: choice)
        if choice.wrappedValue == .other {
            SettingsSegment(options: [(TranslationEngine.openAI, "OpenAI"), (.claude, "Claude")],
                            selection: Binding(get: { engine == .claude ? .claude : .openAI }, set: { select($0) }))
        }
        if model.settings.onlineTranslation {
            keyField
            if checking { ProgressView().tint(SettingsStyle.accent) }
            if failed { SettingsHint(L("settings.engine.badkey")) }
        }
        SettingsHint(L("settings.engine.packnote"))
    }

    private var keyField: some View {
        let name = TranslationEngines.displayName(engine)
        return HStack(spacing: 8) {
            if saved {
                Text(L("settings.engine.key", name))
                Spacer(minLength: 0)
                Label(L("settings.engine.saved"), systemImage: "checkmark.circle.fill")
                    .font(SettingsStyle.caption).foregroundStyle(SettingsStyle.success)
                Button { model.removeKey(engine) } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(SettingsStyle.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L("settings.engine.removekey")))
            } else {
                SecureField(L("settings.engine.key", name), text: $keyText)
                    .focused($keyFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(L("common.save")) { Task { await save() } }
                    .foregroundStyle(SettingsStyle.accentText)
                    .disabled(keyText.trimmingCharacters(in: .whitespaces).isEmpty || checking)
            }
        }
        .modifier(SettingsFieldBackground())
    }

    private func save() async {
        checking = true
        failed = false
        let ok = await model.saveKey(keyText.trimmingCharacters(in: .whitespacesAndNewlines), for: engine)
        checking = false
        if ok { keyText = "" } else { failed = true }
    }
}

// MARK: Gösterim (Mac'teki OBS satırının yerinde)

/// Altyazı nerede görünsün: TV, bu telefon, ikisi de.
struct OutputSettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @Binding var path: [Route]

    private let options: [(SubtitleOutputTarget, String, String, String)] = [
        (.tv, "tv", "output.tv", "output.tv.detail"),
        (.computer, "iphone", "output.phone", "output.phone.detail"),
        (.both, "rectangle.on.rectangle", "output.both", "output.both.detail"),
    ]

    var body: some View {
        SettingsPage(item: .output) {
            SettingsListCard {
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    if index > 0 { SettingsDivider() }
                    row(option.0, symbol: option.1, title: L(option.2), detail: L(option.3))
                }
            }
            if !model.settings.output.showsOnPhone {
                SettingsListCard {
                    SettingsNavRow(symbol: "tv", color: SettingsItem.connection.color, title: L("settings.target"),
                                   detail: tvName) { path.append(.target) }
                }
                if !model.hasPairedTV { SettingsHint(L("connection.tv.none")) }
            }
            RoomSignSettingsCard()
        }
    }

    private var tvName: String {
        guard let tv = model.tv, model.hasPairedTV else { return L("devices.status.notsetup") }
        return tv.name.isEmpty ? "TV" : tv.name
    }

    private func row(_ value: SubtitleOutputTarget, symbol: String, title: String, detail: String) -> some View {
        let selected = model.settings.output == value
        return Button { model.useOutput(value) } label: {
            HStack(spacing: 12) {
                SettingsIcon(symbol: symbol, color: selected ? SettingsItem.output.color : SettingsStyle.border)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(SettingsStyle.text)
                    SettingsHint(detail)
                }
                Spacer(minLength: 8)
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(SettingsStyle.accentText)
                    .opacity(selected ? 1 : 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: SettingsStyle.rowHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: model.settings.output)
    }
}

// MARK: Sistem durumu

/// Konsolun ve TV'nin durumu, cihaz ayrıntıları (Mac'teki Sistem durumu sayfasının telefon hâli).
struct HealthSettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var copied = false

    var body: some View {
        SettingsPage(item: .health) {
            SettingsCard {
                statusRow(model.isXbox ? "Xbox" : "PS5", ok: model.isRunning || model.consolePaired, value: consoleValue)
                SettingsDivider(inset: 0)
                statusRow("TV", ok: model.tvConnected, value: tvValue)
            }
            SettingsCard(L("diag.deviceinfo")) {
                ForEach(DeviceInfo.rows(model), id: \.id) { row in
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.label).foregroundStyle(SettingsStyle.secondary)
                        Spacer(minLength: 8)
                        Text(verbatim: row.value).multilineTextAlignment(.trailing)
                    }
                    .font(.system(size: 14))
                }
                SettingsHint(L("diag.deviceinfo.note"))
                Button(copied ? L("common.copied") : L("diag.deviceinfo.copy")) {
                    UIPasteboard.general.string = DeviceInfo.summary(model)
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(2)); copied = false }
                }
                .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
            }
        }
    }

    private var consoleValue: String {
        if model.isRunning { return model.consoleStatusText }
        return model.consolePaired ? model.consoleName : L("devices.status.notsetup")
    }

    private var tvValue: String {
        guard model.hasPairedTV else { return L("devices.status.notsetup") }
        return model.tvConnected ? L("status.connected") : L("connection.tv.waiting")
    }

    private func statusRow(_ name: String, ok: Bool, value: String) -> some View {
        HStack(spacing: 10) {
            Circle().fill(ok ? SettingsStyle.success : SettingsStyle.warning).frame(width: 9, height: 9)
            Text(verbatim: name).font(SettingsStyle.headline)
            Spacer(minLength: 8)
            Text(verbatim: value)
                .font(.system(size: 14))
                .foregroundStyle(SettingsStyle.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: Yeni Sürümler

struct UpdatesSettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var checking = false
    @State private var checked = false

    var body: some View {
        SettingsPage(item: .updates) {
            SettingsCard {
                HStack(spacing: 12) {
                    NinoLogo(size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "Nino Game Translator").font(SettingsStyle.headline)
                        Text(L("settings.updates.version", AppInfo.version))
                            .font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Button {
                    Task {
                        checking = true
                        await model.refreshUpdateConfig(force: true)
                        checking = false
                        checked = true
                    }
                } label: {
                    HStack(spacing: 8) {
                        if checking { ProgressView().tint(SettingsStyle.text) }
                        Text(L(checking ? "settings.updates.checking" : "settings.updates.check"))
                    }
                }
                .buttonStyle(SettingsButtonStyle(kind: .secondary, fullWidth: true))
                .disabled(checking)
                if checked, model.updateState.notice == nil {
                    Label(L("settings.updates.upToDate"), systemImage: "checkmark.circle.fill")
                        .font(SettingsStyle.caption).foregroundStyle(SettingsStyle.success)
                }
            }
            if let notice = model.updateState.notice {
                AppUpdateCard(notice: notice, unsupported: { if case .required = model.updateState { true } else { false } }())
            }
        }
    }
}

// MARK: Sıfırla

struct ResetSettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.closeSettings) private var closeSettings
    @State private var confirming = false

    var body: some View {
        SettingsPage(item: .reset) {
            SettingsCard {
                SettingsHint(L("settings.reset.confirmMessage"))
                Button(L("settings.reset.everything")) { confirming = true }
                    .buttonStyle(SettingsButtonStyle(kind: .danger, fullWidth: true))
            }
        }
        .alert(L("settings.reset.confirmTitle"), isPresented: $confirming) {
            Button(L("settings.reset.everything"), role: .destructive) {
                // Önce sayfalar kapanır; yoksa kurulum bitince eski yığın yeniden açılır.
                closeSettings?()
                model.resetSetup()
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("settings.reset.confirmMessage"))
        }
    }
}
