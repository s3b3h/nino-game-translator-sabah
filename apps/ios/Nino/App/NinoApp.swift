// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import NinoCore
import SwiftUI
import UIKit
import UserNotifications

/// Nino Game Translator: tamamen ücretsiz; hesap istemez, ölçüm ve izleme yapmaz.
@main
struct NinoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false

    init() {
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let folders = AppFolders.prepare()
        if !testing { SessionLog.shared.start(folder: folders.logs) }
        let model: AppModel
        if testing {
            model = AppModel(store: MemoryStore(), defaults: UserDefaults(suiteName: "nino-tests") ?? .standard,
                             folders: folders, ephemeral: true)
        } else if let demo = Self.screenshotModel(folders: folders) {
            model = demo
        } else {
            model = AppModel(store: KeychainStore(), folders: folders)
            AppTelemetry.start(folders: folders)
            model.keepScreenAwake = { ScreenAwake.set($0, for: .translation) }
            model.onConnectionLost = { ConnectionAlert.post() }
        }
        AppModel.current = model
        _model = StateObject(wrappedValue: model)
    }

    /// Hata ayıklama: NINO_SCREENSHOT=home ile kurulum bitmiş gibi açılır (ekran karşılaştırması için; ağa,
    /// Anahtar Zinciri'ne ve gerçek ayarlara dokunmaz).
    private static func screenshotModel(folders: AppFolders) -> AppModel? {
        #if DEBUG
        guard let mode = ProcessInfo.processInfo.environment["NINO_SCREENSHOT"] else { return nil }
        let store = MemoryStore()
        let suite = "nino-screenshot"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        if mode != "welcome" { defaults.set(true, forKey: Keys.welcomeSeen) }
        if mode == "psn" || mode == "pair" { defaults.set("playstation", forKey: Keys.platform) }
        if mode == "xbox" { defaults.set("xbox", forKey: Keys.platform) }
        if mode == "pair" { store.save(Data([1, 2, 3, 4, 5, 6, 7, 8]), for: Keys.accountID) }
        if mode == "target" { defaults.set(true, forKey: Keys.setupSkipped) }
        if let lang = ProcessInfo.processInfo.environment["NINO_SCREENSHOT_LANG"] {
            var s = AppSettings.load(from: defaults)
            s.targetLanguage = lang
            s.save(to: defaults)
        }
        if mode == "home" || mode == "tour" {
            store.save(Data([1, 2, 3, 4, 5, 6, 7, 8]), for: Keys.accountID)
            store.save(PairedConsole(host: "192.168.1.103", name: "PS5-002", registKey: Data(count: 16), morning: Data(count: 16)),
                       for: Keys.console)
            store.save(true, for: Keys.setupComplete)
            defaults.set(mode == "home", forKey: Keys.coachTourDone)
            var s = AppSettings.load(from: defaults)
            s.output = .computer
            s.save(to: defaults)
        }
        if ProcessInfo.processInfo.environment["NINO_SCREENSHOT_TVUPDATE"] != nil {
            store.save(PairedTV(name: "Salon", host: "192.168.1.50", brand: .androidTV), for: Keys.tv)
        }
        // NINO_SCREENSHOT_TVPAIRED=1: o TV eşlenmiş sayılır (Bağlantı › Televizyon kartı için).
        if ProcessInfo.processInfo.environment["NINO_SCREENSHOT_TVPAIRED"] != nil { store.save("", for: Keys.tvKey) }
        // NINO_SCREENSHOT_OUTPUT=tv: altyazı TV'de, TV eşlenmiş (ana ekran şeridindeki TV öğesi için).
        if ProcessInfo.processInfo.environment["NINO_SCREENSHOT_OUTPUT"] == "tv" {
            store.save(PairedTV(name: "Salon", host: "192.168.1.50", brand: .androidTV), for: Keys.tv)
            store.save("", for: Keys.tvKey)
            var s = AppSettings.load(from: defaults)
            s.output = .tv
            s.save(to: defaults)
        }
        // NINO_SCREENSHOT_DOWNLOADS=8279: TV'deki "Toplam indirme" sayacı için örnek sayı.
        if let n = ProcessInfo.processInfo.environment["NINO_SCREENSHOT_DOWNLOADS"].flatMap({ Int($0) }) {
            defaults.set(n, forKey: Keys.downloadTotal)
        }
        // NINO_SCREENSHOT_PLATFORM=xbox: ana ekran Xbox seçilmiş gibi açılır (Bağlantı › Xbox kartı için).
        if ProcessInfo.processInfo.environment["NINO_SCREENSHOT_PLATFORM"] == "xbox" { defaults.set("xbox", forKey: Keys.platform) }
        let model = AppModel(store: store, defaults: defaults, folders: folders, ephemeral: true)
        // NINO_SCREENSHOT_TVUPDATE=1: TV'de eski Nino varmış gibi güncelleme kartı görünür.
        if ProcessInfo.processInfo.environment["NINO_SCREENSHOT_TVUPDATE"] != nil {
            model.tvPackageVersions = [.androidTV: "4.5.0"]
            model.tvAppSeenVersion = "0.1.0-beta.37"
        }
        // NINO_SCREENSHOT_FULLSCREEN=phone|map: yatay altyazı ekranı örnek altyazı ve ekran öğeleriyle açılır.
        if let sample = ProcessInfo.processInfo.environment["NINO_SCREENSHOT_FULLSCREEN"] {
            Self.fillLandscapeSample(model, kind: sample, arabic: model.settings.targetLanguage == "ar")
        }
        // NINO_SCREENSHOT_UPDATE=optional|required: güncelleme kartı ya da zorunlu güncelleme ekranı.
        if let mode = ProcessInfo.processInfo.environment["NINO_SCREENSHOT_UPDATE"] { model.updateTestMode = mode }
        return model
        #else
        return nil
        #endif
    }

    #if DEBUG
    private static func fillLandscapeSample(_ model: AppModel, kind: String, arabic: Bool) {
        typealias E = GameReading.ScreenElement
        func box(_ l: Double, _ t: Double, _ r: Double, _ b: Double) -> GameReading.Box { .init(left: l, top: t, right: r, bottom: b) }
        var els: [E] = []
        if kind == "phone" || kind == "longchat" {
            var back = E.Style(background: "#101014", lineHeight: 0.02)
            back.backdrop = true
            els.append(E(kind: .phone, id: "00-zemin", box: box(0.60, 0.15, 0.95, 0.85), text: "", style: back))
            els.append(E(kind: .phone, id: "01-baslik", box: box(0.74, 0.17, 0.81, 0.20), text: "Dunk"))
            let long: [(String, Bool)] = [
                ("Selam kanka, Dunk ben. Lucia bana numaranı verdi.", false),
                ("Sana söyledi mi bilmiyorum ama satmam için mal bırakmak istersen, dışarıda park ettiğim arabanın bagajına atabilirsin.", false),
                ("Selam Dunk. Olur.", true), ("Ne zaman geliyorsun?", false), ("Akşama doğru. Kapıyı açık bırak.", true),
                ("Tamam ama kimseye söyleme. Bu iş aramızda kalsın.", false), ("Merak etme.", true), ("Dayan, kanka!!", false),
            ]
            let lines: [(String, Bool)] = kind == "longchat" ? long : arabic
                ? [("أهلًا يا صاحبي، أنا دانك. لوسيا أعطتني رقمك.", false), ("أهلًا دانك. تمام.", true), ("انتظر يا صاحبي!!", false)]
                : [("Selam kanka, Dunk ben. Lucia bana numaranı verdi.", false),
                   ("Sana söyledi mi bilmiyorum ama satmam için mal bırakmak istersen, dışarıda park ettiğim arabanın bagajına atabilirsin.", false),
                   ("Selam Dunk. Olur.", true), ("Dayan, kanka!!", false)]
            for (i, l) in lines.enumerated() {
                let top = 0.25 + Double(i) * 0.07
                els.append(E(kind: .phone, id: String(format: "%02d", i + 2),
                             box: l.1 ? box(0.80, top, 0.94, top + 0.08) : box(0.61, top, 0.86, top + 0.08), text: l.0,
                             style: E.Style(background: l.1 ? "#ffffff" : "#2a2a2a", bubble: true)))
            }
        } else {
            var card = E.Style(lineHeight: 0.03)
            card.card = true
            els.append(E(kind: .map, id: "kart", box: box(0.6, 0.3, 0.9, 0.5),
                         text: arabic ? "أودِع النقود في BuckMe\nاستخدم الدليل أو BuckMe لإيجاد صراف قريب.\nأودِع النقود في حسابك الجاري عبر الصراف."
                                      : "BUCKME'YE PARA YATIR\nYakındaki ATM'leri bulmak için dizini ya da BuckMe'yi kullan.\nBuckMe vadesiz hesabına bir ATM'den nakit yatır.",
                         style: card))
            els.append(E(kind: .messageCard, id: "card", box: box(0.7, 0.1, 0.95, 0.15),
                         text: arabic ? "برايان: أين أنت؟" : "Brian: Neredesin? Herkes seni bekliyor."))
        }
        els.append(E(kind: .questStrip, id: "quest", box: box(0.3, 0.88, 0.7, 0.92),
                     text: arabic ? "اضغط مطولًا ⟦T1⟧ للتفاعل مع شريكك" : "Ortağınla etkileşime geçmek için ⟦T1⟧ basılı tut",
                     icons: [LinkIcon(id: "T1", name: "dpad-right")]))
        model.showScreenElements(els)
        model.showSampleSubtitle(id: 1, text: arabic ? "إذا كنت تسمع هذا،" : "Bunu duyuyorsan,")
        model.showSampleSubtitle(id: 2, text: arabic ? "كيرك: أنا أتعقّب قرد الظربان الآن." : "KIRK: Skunk ape'i aktif olarak takip ediyorum.")
    }
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(DeviceTranslationHost())
                .environmentObject(model)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                ScreenAwake.reapply()
                Task { await model.renewLGSessionIfDue() }
                let returning = wasInBackground
                wasInBackground = false
                if returning {
                    AppTelemetry.foreground()
                    AppDiagnosis.shared.note("app.foreground")
                }
                model.becameActive(afterBackground: returning)
            case .background:
                AppTelemetry.background()
                AppDiagnosis.shared.note("app.background")
                model.enteredBackground()
                SessionLog.shared.flush()
                wasInBackground = true
            default:
                break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Ekranın izin verilen yönleri (tam ekran altyazıda yatay istenir).
    static var orientations: UIInterfaceOrientationMask = DS.isPad ? .all : .portrait

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.orientations
    }
}

/// Ekran yönü isteği (iPad'de hiçbir şey yapmaz).
@MainActor
enum Orientation {
    static func request(_ mask: UIInterfaceOrientationMask) {
        guard !DS.isPad else { return }
        AppDelegate.orientations = mask
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
        }
    }
}

/// PS5 bağlantısı kendiliğinden koptuğunda gösterilen yerel bildirim. Uygulama öndeyken durum ekranda göründüğü için
/// gönderilmez; hep aynı kimlikle gönderildiği için art arda kopmalarda yalnız sonuncusu kalır.
@MainActor
enum ConnectionAlert {
    private static let center = UNUserNotificationCenter.current()

    static func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post() {
        if UIApplication.shared.applicationState == .active { return }
        let note = UNMutableNotificationContent()
        note.title = L("notify.ps5.lost")
        note.body = L("notify.stopped")
        note.sound = .default
        center.add(UNNotificationRequest(identifier: "connection-lost", content: note, trigger: nil))
    }
}

/// Çeviri ve TV kurulumu sürerken ekran kararmasın (iOS uygulamayı askıya alıp bağlantıları keser).
@MainActor
enum ScreenAwake {
    enum Reason: Hashable { case translation, tvInstall }
    private static var reasons: Set<Reason> = []
    private static var timer: Timer?

    static func set(_ on: Bool, for reason: Reason) {
        if on { reasons.insert(reason) } else { reasons.remove(reason) }
        reapply()
        timer?.invalidate()
        timer = nil
        if !reasons.isEmpty {
            timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in
                Task { @MainActor in reapply() }
            }
        }
    }

    static func reapply() {
        let on = !reasons.isEmpty
        if on { UIApplication.shared.isIdleTimerDisabled = false }
        UIApplication.shared.isIdleTimerDisabled = on
    }
}
