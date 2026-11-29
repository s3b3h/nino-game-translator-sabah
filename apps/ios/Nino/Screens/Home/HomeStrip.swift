// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// Ana ekranın altı. iPad: şerit (Mac `BottomStrip`; solda durumlar, ortada güncelleme, sağda çeviri). Telefon: tek
/// durum kartı (robot, PS5/TV/Çeviri, güncelleme).
struct HomeStrip: View {
    @EnvironmentObject private var model: AppModel
    let phase: HomeScreen.Phase
    /// Ön izlemede (PS5'siz deneme) öğeler bir yere götürmez.
    var interactive = true
    /// Telefonda kartın solunda "Nino'ya Sor" robotu (tur sürerken ve önizlemede yok).
    var showsAssistant = false
    let open: (Route) -> Void

    var body: some View {
        if DS.isPad { padStrip } else { phoneCard }
    }

    /// iPad: tek satır şerit (Mac `BottomStrip`); sığmazsa iki satır.
    private var padStrip: some View {
        VStack(spacing: 0) {
            Rectangle().fill(HomeStyle.edge).frame(height: 1)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    statuses.frame(maxWidth: .infinity, alignment: .leading)
                    HomeUpdateCenter().fixedSize()
                    translation.frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(minHeight: 44)
                VStack(alignment: .leading, spacing: 8) {
                    statuses
                    HStack(alignment: .center, spacing: 12) {
                        translation.layoutPriority(1)
                        Spacer(minLength: 0)
                        ViewThatFits(in: .horizontal) {
                            HomeUpdateCenter().fixedSize()
                            HomeUpdateCenter(compact: true).fixedSize()
                        }
                    }
                }
                .padding(.vertical, 10)
            }
            .padding(.horizontal, DS.Space.screen)
            .disabled(!interactive)
        }
    }

    /// Telefon: tek kart. Solda küçük robot, ortada eşit aralıklı üç durum (PS5, TV, Çeviri: nokta, ad, durum),
    /// sağda yazısız güncelleme düğmesi. Önceden robot tek başına solda, altında hizasız iki satır vardı.
    private var phoneCard: some View {
        HStack(alignment: .center, spacing: 12) {
            if showsAssistant {
                AskNinoButton(compact: true)
                    .transition(.scale.combined(with: .opacity))
            }
            // PS5 ve TV yazıları kadar yer alır (kısa ve tam okunur), eşit aralıklı; kalan yer çeviride (oyun adı
            // sığmazsa kısaltılır).
            HStack(alignment: .top, spacing: 16) {
                Button { open(.ps5) } label: { HomeStatusCell(state: consoleState).fixedSize() }
                    .buttonStyle(.plain)
                Button { open(outputRoute) } label: { HomeStatusCell(state: outputState).fixedSize() }
                    .buttonStyle(.plain)
                    .tourAnchor(.target)
                Button { open(.packs) } label: { HomeStatusCell(state: translationState) }
                    .buttonStyle(.plain)
                    .tourAnchor(.packs)
            }
            .disabled(!interactive)
            HomeUpdateCenter(compact: true).fixedSize()
                .disabled(!interactive)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(HomeStyle.glass))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(HomeStyle.edge, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    // MARK: Durumlar

    private var statuses: some View {
        HStack(spacing: 18) {
            Button { open(.ps5) } label: { consoleItem }
                .buttonStyle(.plain)
            Button { open(outputRoute) } label: { outputItem }
                .buttonStyle(.plain)
                .tourAnchor(.target)
        }
        .fixedSize()
    }

    private var consoleItem: some View { HomeStatusItem(state: consoleState) }

    private var consoleState: HomeStatusState {
        let title = model.isXbox ? "Xbox" : "PS5"
        if model.isDemo { return HomeStatusState(color: HomeStyle.live, title: title, value: L("demo.status")) }
        switch phase {
        case .notPaired: return HomeStatusState(color: HomeStyle.tertiary, title: title, value: L("home.status.notpaired"))
        case .ready: return HomeStatusState(color: HomeStyle.accent, title: title, value: L("home.status.ready"))
        case .connecting:
            return HomeStatusState(color: model.problemText == nil ? HomeStyle.accent : HomeStyle.warning, title: title,
                                   value: L("home.status.connecting"), blinking: true)
        case .live: return HomeStatusState(color: HomeStyle.live, title: title, value: L("home.status.connected"))
        }
    }

    /// Altyazının gösterildiği yer: TV seçiliyse TV'nin durumu (Mac'teki gibi), yalnız telefonsa telefon.
    private var outputItem: some View { HomeStatusItem(state: outputState) }

    private var outputState: HomeStatusState {
        if model.settings.output.showsOnPhone {
            let live = model.isDemo || phase == .live
            return HomeStatusState(color: live ? HomeStyle.live : HomeStyle.accent, title: L("home.output.phone"),
                                   value: live ? L("home.status.live") : L("home.status.ready"))
        } else if model.tvUpdateOffer != nil {
            return HomeStatusState(color: HomeStyle.warning, title: "TV", value: L("update.button"))
        } else if !model.hasPairedTV || model.tvAppMissing {
            return HomeStatusState(color: HomeStyle.warning, title: "TV", value: L("home.short.tvSetUp"))
        } else if model.tvConnected {
            return HomeStatusState(color: HomeStyle.live, title: "TV", value: L("home.status.connected"))
        } else {
            return HomeStatusState(color: HomeStyle.tertiary, title: "TV", value: L("home.short.tvWaiting"))
        }
    }

    /// Çeviri: oynanan oyunun paketi, kullanıcının motoru ya da "Nino".
    private var translationState: HomeStatusState {
        let game = TranslationLink.activeGame(model)
        let engine = model.onlineEngineActive ? model.settings.onlineEngine : nil
        let value = game.map(TranslationLink.gameName) ?? engine.map(TranslationEngines.displayName) ?? "Nino"
        return HomeStatusState(color: game != nil ? HomeStyle.live : HomeStyle.accent,
                               title: L("home.translation.label"), value: value,
                               shortValue: game.map { TranslationLink.shortGameName(TranslationLink.gameName($0)) })
    }

    private var outputRoute: Route {
        if model.settings.output.showsOnPhone { return .target }
        if model.tvUpdateOffer != nil { return .tvUpdate }
        if model.tvAppMissing && model.hasPairedTV { return .tvInstall }
        return .target
    }

    // MARK: Çeviri

    private var translation: some View {
        TranslationLink { open(.packs) }
            .tourAnchor(.packs)
    }
}

/// Şeridin ortasındaki güncelleme durumu (Mac `UpdateCenter`): "Güncellemelere bak ↻"; bakınca "Güncel" ya da
/// yeni sürüm hapı (dokununca ana ekranın üstündeki güncelleme kartı yeniden açılır).
struct HomeUpdateCenter: View {
    @EnvironmentObject private var model: AppModel
    /// Yer yoksa yalnız simge (yazı erişilebilirlik etiketinde kalır).
    var compact = false
    @State private var checking = false
    @State private var checked = false
    @State private var spin = false

    var body: some View {
        if model.updateState != .none {
            Button { withAnimation { model.updateCardDismissed = false } } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.circle.fill").font(.system(size: 12, weight: .bold))
                    if !compact { Text(L("update.optional.title")).font(.system(size: 13, weight: .semibold)).lineLimit(1) }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(HomeStyle.accent))
            }
            .buttonStyle(.plain)
        } else {
            Button(action: check) {
                HStack(spacing: 6) {
                    Group {
                        if compact {
                            EmptyView()
                        } else if checking {
                            Text(L("home.update.checking"))
                        } else if checked {
                            Label(L("home.update.upToDate"), systemImage: "checkmark").labelStyle(.titleAndIcon)
                        } else {
                            Text(L("home.update.check"))
                        }
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(HomeStyle.secondary)
                    .lineLimit(1)
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(HomeStyle.secondary)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(HomeStyle.secondary.opacity(0.12)))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(checking)
            .accessibilityLabel(Text(L("home.update.check")))
        }
    }

    private func check() {
        checking = true
        withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { spin = true }
        Task {
            let began = Date()
            await model.refreshUpdateConfig(force: true)
            // Dönen ok bir an görünsün.
            let wait = 0.8 - Date().timeIntervalSince(began)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            withAnimation(.default) { spin = false }
            checking = false
            checked = true
        }
    }
}
