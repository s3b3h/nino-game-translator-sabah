// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Observation
import SwiftUI

/// Ana pencerenin yalnız arayüze ait, uygulama açık kaldıkça süren durumu.
/// Motorla ilgisi yoktur; `AppState`'e konmaz.
@MainActor
@Observable
public final class HomeUIState {
    /// Açılış animasyonu bitti mi (bitmeden ana ekran kurulmaz, robot görünmez).
    public var splashFinished: Bool
    /// Salondaki fiş gösterisi bu açılışta oynadı mı (Ayarlar'dan dönünce yeniden oynamaz).
    public var livingRoomIntroPlayed: Bool
    /// "Başladı" balonu gösterilsin mi.
    public var startedBubbleVisible = false
    /// Hazırlanırken gelen tıklama: hazırlık bitince çeviri durdurulacak.
    private(set) var stopWhenReady = false
    /// Fiş balonunun görünürlük kuralları ve şu anki sonucu (salon sahnesi buna göre soldurur).
    public private(set) var plugHint: PlugHintVisibility
    public private(set) var plugHintVisible: Bool
    /// Oyun odası sorusu açık mı ve alandaki ad (RoomQuestion.swift).
    public var roomQuestionOpen = false
    public var roomQuestionDraft = ""
    /// Kalıcı küçük bayrakların yeri (fiş kullanıldı, oyun odası soruldu). nil: bellekte, soru hiç sorulmaz.
    @ObservationIgnored let hintDefaults: UserDefaults?
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private var hintTimer: Task<Void, Never>?

    /// - Parameters:
    ///   - skipIntro: Testlerde ve ekran görüntülerinde açılış ve fiş gösterisi oynamaz.
    ///   - hintDefaults: "Fiş bir kez kullanıldı" bayrağının yeri (uygulamada `.standard`). Yoksa bayrak bellekte ve
    ///     kullanılmış sayılır (balon soluk başlar).
    ///   - clock: Saat (testlerde sahte).
    public init(skipIntro: Bool = false, hintDefaults: UserDefaults? = nil, clock: @escaping () -> Date = Date.init) {
        splashFinished = skipIntro
        livingRoomIntroPlayed = skipIntro
        self.hintDefaults = hintDefaults
        self.clock = clock
        let learned = hintDefaults.map { $0.bool(forKey: PlugHintVisibility.learnedKey) } ?? true
        plugHint = PlugHintVisibility(learned: learned)
        plugHintVisible = !learned
    }

    // MARK: Fiş balonu

    /// Fare prizin, fişin ya da balonun üstüne geldi/çıktı.
    public func plugHintHover(_ inside: Bool) {
        plugHint.hoverChanged(inside, now: clock())
        refreshPlugHint()
    }

    /// Zamanlayıcı da bunu çağırır: görünürlüğü saate göre yeniden hesaplar, sonraki değişimi kurar.
    public func refreshPlugHint() {
        let now = clock()
        let visible = plugHint.isVisible(at: now)
        if visible != plugHintVisible { plugHintVisible = visible }
        hintTimer?.cancel()
        hintTimer = nil
        guard let next = plugHint.nextChange(after: now) else { return }
        let wait = next.timeIntervalSince(now)
        hintTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(wait * 1000) + 20))
            guard !Task.isCancelled else { return }
            self?.refreshPlugHint()
        }
    }

    private func plugUsed() {
        let wasLearned = plugHint.learned
        plugHint.plugUsed(now: clock())
        if !wasLearned { hintDefaults?.set(true, forKey: PlugHintVisibility.learnedKey) }
        refreshPlugHint()
    }

    /// Takma/çıkarma kuralı (ana-ekran.md §4.8; cam anahtarda da aynısı).
    public func togglePlug(_ state: AppState) {
        plugUsed()
        switch state.translation {
        case .starting:
            // Hazırlık sürüyor: tıklama kaybolmasın, hazırlık bitince durdurulur.
            stopWhenReady = true
            hintDefaults?.set(true, forKey: AdminModeRules.userUnpluggedKey)
        case .on:
            state.stopTranslation()
            // Kullanıcı fişi kendisi çıkardı: admin modu uygulama yeniden açılınca çeviriyi kendiliğinden başlatmaz.
            hintDefaults?.set(true, forKey: AdminModeRules.userUnpluggedKey)
        case .off:
            if state.setupPaused {
                // Yarıda bırakılan kurulum: fiş kaldığı adımı açar.
                state.resumeSetup()
            } else if state.canStart {
                hintDefaults?.set(false, forKey: AdminModeRules.userUnpluggedKey)
                state.startTranslation()
            } else {
                state.openSetup(at: .console)
            }
        }
    }

    /// Ana ekranda Enter: fişe tıklamakla aynı (aynı canlanma). Sayfa açıkken ya da kurulum sürerken işlenmez.
    /// - Returns: Tuş işlendi mi.
    @discardableResult
    public func handleReturnKey(_ state: AppState) -> Bool {
        guard state.activeSheet == nil, state.showsHome, splashFinished, !roomQuestionOpen else { return false }
        togglePlug(state)
        return true
    }

    /// Çeviri durumu değişince çağrılır (ana pencere bağlar).
    public func translationChanged(_ state: AppState, from old: TranslationPhase) {
        if old == .starting, state.translation != .starting, stopWhenReady {
            stopWhenReady = false
            if state.translation == .on { state.stopTranslation() }
        }
        if state.translation == .off { stopWhenReady = false }
    }
}
