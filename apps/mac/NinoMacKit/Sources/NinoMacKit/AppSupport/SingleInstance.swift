// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit

/// Nino ve Nino Admin aynı paket kimliğini, ayarları, Anahtar Zinciri'ni ve ağ kapılarını (8787, 47800) paylaşır;
/// ikisi aynı anda çalışamaz. Açılışta öteki açıksa kullanıcıya sorulur: "Öbürünü kapat ve bunu aç" ya da vazgeç.
@MainActor
enum SingleInstance {
    /// Aynı kimlikle çalışan başka bir (pencereli) Nino. Yardımcı süreçler (`--ocr-helper`) pencere açmadığı için sayılmaz.
    static func others(bundleID: String?, selfPID: pid_t) -> [NSRunningApplication] {
        guard let bundleID else { return [] }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != selfPID && $0.activationPolicy == .regular && !$0.isTerminated }
    }

    static func ensure() {
        let running = others(bundleID: Bundle.main.bundleIdentifier, selfPID: ProcessInfo.processInfo.processIdentifier)
        guard let other = running.first else { return }
        let otherName = other.localizedName ?? "Nino"
        let myName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Nino"
        let lang = NinoL10n.languageCode(for: Locale.current)
        func t(_ key: String, _ args: CVarArg...) -> String {
            NinoL10n.string(key, table: "Home", language: lang, arguments: args)
        }
        let alert = NSAlert()
        alert.messageText = t("home.instance.title %@", otherName)
        alert.informativeText = t("home.instance.body %@ %@", otherName, myName)
        alert.addButton(withTitle: t("home.instance.switch %@", otherName))
        alert.addButton(withTitle: t("home.instance.cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else {
            other.activate()
            exit(0)
        }
        for app in running { app.terminate() }
        // Öbürünün kapılarını ve yardımcılarını bırakması için en çok 10 sn beklenir.
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, running.contains(where: { !$0.isTerminated }) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        for app in running where !app.isTerminated { app.forceTerminate() }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
    }
}
