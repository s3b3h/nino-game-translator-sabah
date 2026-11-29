// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import SwiftUI

/// Ana pencerede Esc ve ⌘W: açık sayfayı ya da sihirbazı kapatır (`AppState.handleCloseKey`), ana pencereyi değil.
/// Kapatılacak bir şey yoksa (ana ekran) tuş olduğu gibi geçer: ⌘W pencereyi kapatır.
/// Yalnız ana pencere ve onun sayfası; uyarı pencereleri (alert) ve başka pencereler tuşu kendisi alır.
struct CloseKeyShortcut: NSViewRepresentable {
    /// Tuş işlendi mi (işlendiyse olay yutulur).
    let onClose: @MainActor () -> Bool

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.onClose = onClose
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) { view.onClose = onClose }

    static func dismantleNSView(_ view: MonitorView, coordinator: ()) { view.stop() }

    static let escapeKeyCode: UInt16 = 53
    /// ANSI W tuşu (Latin olmayan klavye düzenlerinde karakter "w" gelmez).
    static let wKeyCode: UInt16 = 13

    /// Tuş Esc (değiştiricisiz) ya da ⌘W mi.
    static func isCloseKey(keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags) -> Bool {
        let mods = modifiers.intersection([.command, .option, .control, .shift])
        if keyCode == escapeKeyCode { return mods.isEmpty }
        guard mods == [.command] else { return false }
        let chars = characters?.lowercased() ?? ""
        if chars == "w" { return true }
        return keyCode == wKeyCode && !chars.unicodeScalars.allSatisfy(\.isASCII)
    }

    /// Olay bu pencerede kapatmaya mı gitmeli (ana pencere ya da onun sayfası; yazı birleştirme sürmüyor).
    @MainActor
    static func shouldHandle(keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool,
                             window: NSWindow?, eventWindow: NSWindow?) -> Bool {
        guard !isRepeat, isCloseKey(keyCode: keyCode, characters: characters, modifiers: modifiers) else { return false }
        guard let window, let eventWindow else { return false }
        guard eventWindow === window || eventWindow.sheetParent === window else { return false }
        // Giriş yöntemiyle yazı birleştirilirken Esc birleştirmeyi iptal eder.
        if let text = eventWindow.firstResponder as? NSTextView, text.hasMarkedText() { return false }
        return true
    }

    /// İzleyicinin her tuş olayında yaptığı: kapatma tuşuysa ve bu pencereye aitse `onClose`.
    /// - Returns: Olay yutulsun mu.
    @MainActor
    static func handle(_ event: NSEvent, in window: NSWindow?, onClose: () -> Bool) -> Bool {
        guard event.type == .keyDown else { return false }
        return shouldHandle(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
                            modifiers: event.modifierFlags, isRepeat: event.isARepeat,
                            window: window, eventWindow: event.window) && onClose()
    }

    final class MonitorView: NSView {
        var onClose: (@MainActor () -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                let handled = MainActor.assumeIsolated {
                    CloseKeyShortcut.handle(event, in: self.window) { self.onClose?() ?? false }
                }
                return handled ? nil : event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
