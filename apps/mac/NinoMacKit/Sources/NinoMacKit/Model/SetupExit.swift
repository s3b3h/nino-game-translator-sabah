// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

// Sihirbazdan ve sayfalardan çıkış: × düğmesi, "Bitti", Esc ve ⌘W hep buradan geçer.

/// Çıkış isteğinin sonucu (testler ve kısayol bunu okur).
public enum CloseOutcome: Equatable, Sendable {
    /// Açık sayfa (Ayarlar, Geçmiş, Hakkında…) kapandı.
    case closedSheet
    /// Tek adım için açılmış sihirbaz kapandı, ana ekrana dönüldü.
    case closedSetup
    /// İlk kurulumda: "Kurulumdan çıkılsın mı?" sorusu açıldı.
    case askedToLeave
    /// Soru açıkken: soru kapandı, kurulumda kalındı.
    case stayed
    /// Kapatılacak bir şey yok (ana ekran); tuş pencereye gider.
    case ignored
}

public extension AppState {
    /// Sihirbaz kurulum bitmişken ana ekrandan ya da Ayarlar'dan tek adım için mi açıldı.
    var setupIsSingleStep: Bool { setupOpenedFromHome && !isSetupComplete }

    /// Sihirbazdaki ×: tek adım için açıldıysa ana ekrana döner; ilk kurulumda önce sorar.
    @discardableResult
    func closeSetup() -> CloseOutcome {
        guard !showsHome else { return .ignored }
        if setupOpenedFromHome {
            returnHomeFromSetup()
            return .closedSetup
        }
        setup.exitQuestionOpen = true
        return .askedToLeave
    }

    /// Tek adım için açılmış sihirbazda "Bitti": ana ekrana döner. "Kurulum bitti" kaydı zaten vardır, yeniden yazılmaz.
    func returnHomeFromSetup() {
        setup.captureGuideOpen = false
        setup.exitQuestionOpen = false
        overlayAdjusting = false
        setupOpenedFromHome = false
        setupStep = .done
    }

    /// "Kurulumdan çıkılsın mı?" › Çık: ana ekran görünür; adım ve yapılanlar saklanır, "bitti" kaydı yazılmaz.
    func leaveSetupForNow() {
        setup.captureGuideOpen = false
        setup.exitQuestionOpen = false
        overlayAdjusting = false
        setupPaused = true
    }

    /// "Kurulumdan çıkılsın mı?" › Kurulumda Kal.
    func stayInSetup() {
        setup.exitQuestionOpen = false
    }

    /// Ana ekrandaki "Kuruluma Devam Et": yarıda bırakılan adımdan sürer.
    func resumeSetup() {
        guard setupPaused else { return }
        setupPaused = false
        setup.exitQuestionOpen = false
    }

    /// Esc ve ⌘W: önce açık sayfa, sonra sihirbaz. Ana ekranda hiçbir şey yapmaz (⌘W pencereyi kapatır).
    @discardableResult
    func handleCloseKey() -> CloseOutcome {
        if activeSheet != nil {
            activeSheet = nil
            return .closedSheet
        }
        guard !showsHome else { return .ignored }
        if setup.exitQuestionOpen {
            stayInSetup()
            return .stayed
        }
        return closeSetup()
    }
}
