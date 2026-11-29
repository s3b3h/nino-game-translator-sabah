// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import AppKit
import Observation
import SwiftUI

// Ekran dışı altyazı penceresi (ana-ekran.md §11): kenarsız, odak almayan, her şeyin üstünde yüzen panel.
// Pencere yönetimi basit tutuldu; görünüş SwiftUI'da (`SubtitleOverlayContent`).

/// Ayar kipinde klavye alabilen, öbür zamanlarda odak almayan panel.
/// Ekranın üst kenarından ve yanlardan taşabilir: AppKit'in varsayılan kısıtı paneli menü çubuğunun altında
/// tutuyordu, yazı da panelin altında durduğu için yazı ekranın yukarısına çıkamıyordu.
final class SubtitleOverlayPanel: NSPanel {
    var allowsKey = false
    /// Ekranda kalması gereken alt şeridin (yazının) yüksekliği.
    var keepVisibleHeight: CGFloat = 120
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        SubtitleOverlayController.allowedFrame(frameRect, strip: keepVisibleHeight,
                                               screens: NSScreen.screens.map(\.frame))
    }
}

/// İlk tıklama da çalışsın (öndeki uygulama değişmeden taşıma, "Bitti"). `catches` verilirse yalnız onun
/// kabul ettiği noktalar (görünen yazı) tıklama alır; öbür yerlerde vuruş testi boş döner.
final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    /// Görünüm koordinatında (sol üst başlangıç) nokta tıklama almalı mı; nil ise her yer alır.
    var catches: ((CGPoint) -> Bool)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if let catches {
            let local = convert(point, from: superview)
            let topLeft = isFlipped ? local : CGPoint(x: local.x, y: bounds.height - local.y)
            guard catches(topLeft) else { return nil }
        }
        return super.hitTest(point)
    }
}

/// Katman penceresinin fareyle ilişkisi.
enum OverlayMouseMode: Equatable {
    /// Her yer tıklama alır (ayar kipi; oyun alanına bağlıyken "Tıklamaları geçir" kapalı).
    case all
    /// Hiçbir yer tıklama almaz ("Tıklamaları geçir" açık).
    case none
    /// Yalnız görünen yazı tutulup taşınır; öbür her yer tıklamayı alttaki pencereye geçirir.
    case textOnly
}

@MainActor
public final class SubtitleOverlayController {
    /// Eski kaydı korumak için ad aynen kalır.
    public static let savedFrameName = "NinoSubtitleWindow"

    private let state: AppState
    private let stack = SubtitleStack()
    private(set) var panel: SubtitleOverlayPanel?
    private var started = false
    /// Görünen yazıların (satırlar, ek alan kutuları) pencere içindeki yerleri; sol üst başlangıçlı.
    var textRects: [CGRect] = []
    private var mouseMode: OverlayMouseMode = .all
    private var hoverTimer: Timer?
    private var showsHandCursor = false
    /// Kullanıcının koyduğu yer (sol alt başlangıç; yükseklik yazı boyundan gelir). Yalnız kullanıcı taşıyıp
    /// bırakınca değişir: ekran değişimi, uyku, Dock ya da AppKit'in kendi taşımaları buna yazılmaz.
    private(set) var userFrame: NSRect?
    private var userFrameLoaded = false
    /// Oyun penceresine bağlı kipte son bilinen oyun alanı: pencere bir an kaybolunca altyazı başka yere zıplamaz.
    private var lastGameArea: CGRect?
    /// Şu an oyun alanını izliyor mu (izlerken kullanıcının yeri ne kullanılır ne de değiştirilir).
    private var followingGameArea = false
    private var systemObservers: [NSObjectProtocol] = []
    /// Kullanıcı dışı yer değişikliklerinin günlüğü (altyazı günlüğüne yazılır).
    public var log: ((String) -> Void)?

    public init(state: AppState) {
        self.state = state
    }

    /// Modele bağlar: görünürlük, fare geçişi, boy ve satırlar durumla birlikte güncellenir.
    public func start() {
        guard !started else { return }
        started = true
        observeSystem()
        observe()
    }

    /// Ekran değişimi, ekranın uyanması ve pencerenin kendiliğinden taşınması: kullanıcının yeri geri konur.
    private func observeSystem() {
        let center = NotificationCenter.default
        systemObservers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                  object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.keepUserFrame(reason: "ekran değişti") }
        })
        systemObservers.append(center.addObserver(forName: NSWindow.didMoveNotification, object: nil,
                                                  queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel, note.object as? NSWindow === panel else { return }
                self.keepUserFrame(reason: "pencere taşındı")
            }
        })
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            systemObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.keepUserFrame(reason: "ekran uyandı ya da masaüstü değişti") }
            })
        }
    }

    private func observe() {
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    /// Görünür mü: altyazı bilgisayarda ve (satır var, ek alan var ya da ayar kipinde).
    static func shouldShow(_ state: AppState) -> Bool {
        state.subtitlesOnComputer
            && (state.lastLine != nil || state.overlayTestLine != nil || !state.extraAreaTexts.isEmpty
                || state.overlayAdjusting)
    }

    private func update() {
        let show = Self.shouldShow(state)
        let adjusting = state.overlayAdjusting
        let clickThrough = state.settings.overlayClickThrough
        let fontSize = state.settings.style.fontSize
        let gameArea = followedGameArea()
        if let line = state.lastLine?.translated, !line.isEmpty {
            stack.push(line, stackPrevious: state.settings.style.stackPrevious)
        } else if let test = state.overlayTestLine {
            // Kurulumdaki "Altyazıyı göster" denemesi.
            stack.push(test, stackPrevious: false)
        } else if adjusting {
            if stack.visibleLines.isEmpty {
                stack.showSample(NinoL10n.string("home.overlay.sample", table: HomeText.table,
                                                 language: MainWindowView.interfaceLanguage(for: state.settings.targetLanguage)))
            }
        } else {
            stack.clear()
        }
        guard show else {
            panel?.orderOut(nil)
            setMouseMode(.all)
            return
        }
        let panel = self.panel ?? makePanel()
        endStuckDrag()
        panel.allowsKey = adjusting
        setMouseMode(Self.mouseMode(adjusting: adjusting, clickThrough: clickThrough,
                                    followsGameArea: !adjusting && gameArea != nil))
        layout(panel, fontSize: fontSize, gameArea: adjusting ? nil : gameArea)
        updateHiddenTop()
        if adjusting { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
    }

    private func makePanel() -> SubtitleOverlayPanel {
        let panel = SubtitleOverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 240),
                                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                                         defer: true)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        let content = SubtitleOverlayContent(state: state, stack: stack, mover: self)
            .environment(\.layoutDirection, .leftToRight)
        let host = ClickThroughHostingView(rootView: content)
        host.catches = { [weak self] point in
            MainActor.assumeIsolated { self?.catchesClick(at: point) ?? true }
        }
        panel.contentView = host
        panel.keepVisibleHeight = Self.textStripHeight(fontSize: state.settings.style.fontSize,
                                                       scale: (NSScreen.main?.frame.height ?? 1080) / 1080)
        // AppKit'in kendi kayıt düzeni (`setFrameAutosaveName`) kullanılmaz: açılışta kaydı, kaydedildiği ekranın
        // ölçüsüne göre yeniden hesaplayıp yeri değiştiriyor, ekran değişince kendi taşımalarını da kaydediyordu.
        loadUserFrame()
        panel.setFrame(anchoredFrame(height: panel.frame.height, strip: panel.keepVisibleHeight), display: false)
        self.panel = panel
        return panel
    }

    private var savedFrameKey: String { "NSWindow Frame \(Self.savedFrameName)" }

    private func loadUserFrame() {
        guard !userFrameLoaded else { return }
        userFrameLoaded = true
        userFrame = Self.savedFrame(UserDefaults.standard.string(forKey: savedFrameKey))
    }

    /// Kullanıcı yeri değiştirdi: hemen kaydedilir (AppKit'in biçimiyle; eski sürümler de okur).
    private func storeUserFrame(_ frame: NSRect) {
        userFrame = frame
        userFrameLoaded = true
        UserDefaults.standard.set(Self.savedFrameString(frame), forKey: savedFrameKey)
    }

    static func savedFrameString(_ frame: NSRect) -> String {
        func n(_ v: CGFloat) -> String { String(Int(v.rounded())) }
        let screen = NSScreen.screens.first { $0.frame.intersects(frame) }?.visibleFrame ?? .zero
        return [frame.minX, frame.minY, frame.width, frame.height, screen.minX, screen.minY, screen.width,
                screen.height].map(n).joined(separator: " ") + " "
    }

    /// Kullanıcının yeri (yükseklik verilen); yeri bağlı bir ekranda değilse (monitör çıkarılmış) geçici olarak
    /// varsayılan yer. Kayıt bu geçici yerle değişmez: monitör geri gelince yazı kullanıcının yerine döner.
    private func anchoredFrame(height: CGFloat, strip: CGFloat) -> NSRect {
        Self.anchoredFrame(user: userFrame, height: height, strip: strip, screens: NSScreen.screens.map(\.frame),
                           fallback: Self.defaultFrame(height: height))
    }

    nonisolated static func anchoredFrame(user: NSRect?, height: CGFloat, strip: CGFloat, screens: [NSRect],
                                          fallback: NSRect) -> NSRect {
        guard let user else { return fallback }
        let wanted = NSRect(x: user.minX, y: user.minY, width: user.width, height: height)
        guard isOnConnectedScreen(wanted, strip: strip, screens: screens) else { return fallback }
        return allowedFrame(wanted, strip: strip, screens: screens)
    }

    /// Oyun penceresine bağlı kipte izlenen alan: pencere bir an kaybolunca (akış yeniden kurulurken) son alan.
    private func followedGameArea() -> CGRect? {
        guard state.settings.videoSource == .window else {
            lastGameArea = nil
            return nil
        }
        if let area = state.gameAreaFrame { lastGameArea = area }
        return state.gameAreaFrame ?? lastGameArea
    }

    /// Pencere kullanıcının yerinden kendiliğinden ayrıldıysa geri konur ve günlüğe yazılır.
    private func keepUserFrame(reason: String) {
        guard let panel, panel.isVisible, !followingGameArea, dragStart == nil else { return }
        let wanted = anchoredFrame(height: panel.frame.height, strip: panel.keepVisibleHeight)
        guard !Self.same(panel.frame, wanted) else { return }
        log?("altyazı penceresi kendiliğinden kaydı (\(reason)): \(NSStringFromRect(panel.frame)) → "
             + "\(NSStringFromRect(wanted)) yerine geri kondu")
        panel.setFrame(wanted, display: true)
        updateHiddenTop()
    }

    nonisolated static func same(_ a: NSRect, _ b: NSRect) -> Bool {
        abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.width - b.width) < 0.5
            && abs(a.height - b.height) < 0.5
    }

    // MARK: Yer ve boy (§11.2)

    /// Kayıt "x y genişlik yükseklik ekranX ekranY ekranG ekranY" biçiminde; ilk dördü panelin yeri.
    nonisolated static func savedFrame(_ string: String?) -> NSRect? {
        guard let parts = string?.split(separator: " ").compactMap({ Double($0) }), parts.count >= 4,
              parts[2] > 0, parts[3] > 0 else { return nil }
        return NSRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
    }

    /// Yazının durduğu alt şerit bir ekrana değiyor mu (panelin geri kalanı ekran dışında olabilir).
    nonisolated static func isOnConnectedScreen(_ frame: NSRect, strip: CGFloat, screens: [NSRect]) -> Bool {
        let band = NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: min(max(strip, 1), frame.height))
        return screens.contains { $0.intersects(band) }
    }

    /// Yanlardan taşarken ekranda kalan en az genişlik.
    nonisolated static let minVisibleWidth: CGFloat = 240

    /// Panelin izinli yeri. Üstten ve yanlardan ekran dışına taşabilir; yalnız alttaki yazı şeridi (`strip`
    /// yüksekliği) ekranda kalır, yanlardan da en az `minVisibleWidth` görünür. Alt alta iki ekranın arasında
    /// şerit ikisine birden yayılabilir; şeridin altı hiçbir ekrana değmiyorsa en yakın ekrana çekilir.
    nonisolated static func allowedFrame(_ frame: NSRect, strip: CGFloat, screens: [NSRect]) -> NSRect {
        guard !screens.isEmpty, frame.width > 0, frame.height > 0 else { return frame }
        let stripHeight = min(max(strip, 1), frame.height)
        let band = NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: stripHeight)
        func area(_ r: NSRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }
        func distance(_ s: NSRect) -> CGFloat {
            let dx = max(s.minX - band.maxX, band.minX - s.maxX, 0)
            let dy = max(s.minY - band.maxY, band.minY - s.maxY, 0)
            return dx * dx + dy * dy
        }
        let screen = screens.max { area($0.intersection(band)) < area($1.intersection(band)) }
            .flatMap { area($0.intersection(band)) > 0 ? $0 : nil }
            ?? screens.min { distance($0) < distance($1) }!
        let keepWidth = min(frame.width, minVisibleWidth)
        let x = min(max(frame.minX, screen.minX - (frame.width - keepWidth)), screen.maxX - keepWidth)
        // Şeridin ekrandaki kısmı ekranlarla tamamen örtülüyorsa (iki ekran arası da) olduğu yerde kalır.
        let probe = NSRect(x: max(x, screen.minX), y: frame.minY,
                           width: min(x + frame.width, screen.maxX) - max(x, screen.minX), height: stripHeight)
        let covered = screens.reduce(0) { $0 + area($1.intersection(probe)) } >= area(probe) - 0.5
        let y = covered ? frame.minY : min(max(frame.minY, screen.minY), screen.maxY - stripHeight)
        return NSRect(x: x, y: y, width: frame.width, height: frame.height)
    }

    /// Ekranda kalması gereken yazı şeridi: bir satırlık yazı ve alt boşluğu.
    nonisolated static func textStripHeight(fontSize: Int, scale: CGFloat) -> CGFloat {
        (CGFloat(fontSize) * scale * 1.6 + 32 * scale).rounded()
    }

    /// Ana ekranın görünür alanının %70'i genişliğinde, ortada, alttan %4 yukarıda.
    static func defaultFrame(height: CGFloat) -> NSRect {
        let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = visible.width * 0.7
        return NSRect(x: visible.midX - width / 2, y: visible.minY + visible.height * 0.04, width: width, height: height)
    }

    /// Pencere yüksekliği: yazı boyu × ölçek × 8,1 + 140 × ölçek (yuvarlanır).
    static func height(fontSize: Int, scale: CGFloat) -> CGFloat {
        (CGFloat(fontSize) * scale * 8.1 + 140 * scale).rounded()
    }

    /// Ölçek: pencerenin ekranının yüksekliği / 1080 (oyun alanında alanın yüksekliği / 1080).
    var scale: CGFloat {
        if !state.overlayAdjusting, state.settings.videoSource == .window, let area = state.gameAreaFrame {
            return area.height / 1080
        }
        let screen = panel?.screen ?? NSScreen.main
        return (screen?.frame.height ?? 1080) / 1080
    }

    private func layout(_ panel: SubtitleOverlayPanel, fontSize: Int, gameArea: CGRect?) {
        if let area = gameArea {
            // Oyun alanının altına oturur; kullanıcının kayıtlı yeri değişmez.
            followingGameArea = true
            let scale = area.height / 1080
            let width = area.width * 0.9
            let height = Self.height(fontSize: fontSize, scale: scale)
            panel.setFrame(NSRect(x: area.midX - width / 2, y: area.minY + area.height * 0.03, width: width,
                                  height: height), display: true)
            return
        }
        followingGameArea = false
        panel.keepVisibleHeight = Self.textStripHeight(fontSize: fontSize, scale: scale)
        // Taşırken yer fareden gelir; öbür her durumda pencere kullanıcının yerinde durur (alt kenar sabit,
        // yükseklik yazı boyundan).
        guard dragStart == nil else { return }
        let wanted = anchoredFrame(height: Self.height(fontSize: fontSize, scale: scale), strip: panel.keepVisibleHeight)
        if !Self.same(panel.frame, wanted) { panel.setFrame(wanted, display: true) }
    }

    // MARK: Fare: yalnız yazı tutulur

    /// Ayar kipinde her yer; oyun alanına bağlıyken eskisi gibi (taşınamaz, yeri oyun alanından gelir);
    /// serbestken "Tıklamaları geçir" kapalıysa yalnız yazı, açıksa hiçbir yer tıklama almaz.
    nonisolated static func mouseMode(adjusting: Bool, clickThrough: Bool, followsGameArea: Bool) -> OverlayMouseMode {
        if adjusting { return .all }
        if clickThrough { return .none }
        return followsGameArea ? .all : .textOnly
    }

    /// Nokta (sol üst başlangıçlı pencere koordinatı) görünen bir yazının üstünde mi; kenarda biraz pay var.
    nonisolated static func isOverText(_ point: CGPoint, rects: [CGRect], margin: CGFloat = 6) -> Bool {
        rects.contains { !$0.isEmpty && $0.insetBy(dx: -margin, dy: -margin).contains(point) }
    }

    private func catchesClick(at point: CGPoint) -> Bool {
        mouseMode != .textOnly || dragStart != nil || Self.isOverText(point, rects: textRects)
    }

    private func setMouseMode(_ mode: OverlayMouseMode) {
        mouseMode = mode
        guard let panel else { return }
        switch mode {
        case .all: panel.ignoresMouseEvents = false
        case .none: panel.ignoresMouseEvents = true
        case .textOnly: break
        }
        if mode == .textOnly { startHoverWatch() } else { stopHoverWatch() }
    }

    /// Fare yazının üstüne gelince pencere tıklama almaya başlar (açık el), çıkınca yine geçirir. Pencere
    /// tıklamayı yalnız tümüyle alıp ya da geçirebildiği için imlecin yeri saniyede 20 kez yoklanır.
    private func startHoverWatch() {
        guard hoverTimer == nil else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.hoverTick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
        hoverTick()
    }

    private func stopHoverWatch() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        if showsHandCursor { NSCursor.arrow.set(); showsHandCursor = false }
    }

    private func hoverTick() {
        endStuckDrag()
        guard let panel, let view = panel.contentView, mouseMode == .textOnly else { return }
        let window = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
        let local = view.convert(window, from: nil)
        let point = view.isFlipped ? local : CGPoint(x: local.x, y: view.bounds.height - local.y)
        let dragging = dragStart != nil
        let over = panel.isVisible && (dragging || Self.isOverText(point, rects: textRects))
        if panel.ignoresMouseEvents == over { panel.ignoresMouseEvents = !over }
        if over {
            (dragging ? NSCursor.closedHand : NSCursor.openHand).set()
            showsHandCursor = true
        } else if showsHandCursor {
            NSCursor.arrow.set()
            showsHandCursor = false
        }
    }

    // MARK: Taşıma ve genişletme

    private var dragStart: (mouse: NSPoint, frame: NSRect)?

    func beginDrag() {
        guard let panel else { return }
        // Oyun alanına bağlıyken yer oyun alanından gelir; taşımak kayıtlı yeri bozardı.
        guard state.overlayAdjusting || !(state.settings.videoSource == .window && state.gameAreaFrame != nil) else { return }
        dragStart = (NSEvent.mouseLocation, panel.frame)
        if mouseMode == .textOnly { NSCursor.closedHand.set(); showsHandCursor = true }
    }

    /// Fare imlecinin ekrandaki yeriyle taşır (ekranlar arasında da).
    func drag() {
        guard let panel, let start = dragStart else { return }
        let mouse = NSEvent.mouseLocation
        let wanted = start.frame.offsetBy(dx: mouse.x - start.mouse.x, dy: mouse.y - start.mouse.y)
        panel.setFrame(Self.allowedFrame(wanted, strip: panel.keepVisibleHeight, screens: NSScreen.screens.map(\.frame)),
                       display: true)
        updateHiddenTop()
    }

    /// Ayar kipinin üst çubuğu ("Bitti", yönerge) panelin ekranda kalan üst kısmına iner: panel ekranın üstünden
    /// taşınca çubuk ekran dışında kalıyor, kipten çıkılamıyordu (ayar düğmeleri de o sırada kapalı).
    let chrome = OverlayChrome()

    /// Panelin ekranın üst kenarından taşan yüksekliği (ekran dışı kısım).
    nonisolated static func hiddenTop(panel: NSRect, screens: [NSRect]) -> CGFloat {
        // Panelin altının durduğu ekrandan başlayıp üstüne bitişik ekranlarla görünür tepe bulunur.
        let column = screens.filter { $0.minX < panel.maxX && $0.maxX > panel.minX }
        guard var top = column.filter({ $0.minY <= panel.minY + 1 && $0.maxY > panel.minY }).map(\.maxY).max() else { return 0 }
        while let next = column.filter({ $0.minY <= top + 1 && $0.maxY > top }).map(\.maxY).max() { top = next }
        return max(0, panel.maxY - top)
    }

    private func updateHiddenTop() {
        guard let panel else { return }
        let hidden = Self.hiddenTop(panel: panel.frame, screens: NSScreen.screens.map(\.frame))
        if abs(chrome.hiddenTop - hidden) > 0.5 { chrome.hiddenTop = hidden }
    }

    /// Kenardan genişletme: ortası yerinde kalır, iki yana eşit büyür. En az 320, en çok ekran genişliği.
    func resize(edge: HorizontalEdge) {
        guard let panel, let start = dragStart else { return }
        let dx = NSEvent.mouseLocation.x - start.mouse.x
        let grow = edge == .trailing ? dx : -dx
        let maxWidth = panel.screen?.frame.width ?? 4000
        let width = min(maxWidth, max(320, start.frame.width + 2 * grow))
        panel.setFrame(NSRect(x: start.frame.midX - width / 2, y: start.frame.minY, width: width,
                              height: start.frame.height), display: true)
    }

    func endDrag() {
        guard dragStart != nil else { return }
        dragStart = nil
        guard let panel else { return }
        // Yer hemen kaydedilir; ekran değişmiş olabilir, yeniden ölçülür.
        if !followingGameArea { storeUserFrame(panel.frame) }
        layout(panel, fontSize: state.settings.style.fontSize, gameArea: followingGameArea ? followedGameArea() : nil)
        updateHiddenTop()
        if mouseMode == .textOnly { hoverTick() }
    }

    /// Sürüklenen satır sürükleme sırasında yenisiyle değişince SwiftUI hareketi bitirmeden bırakabiliyor; fare
    /// bırakılmışsa sürükleme burada biter (yoksa yer kaydedilmez, pencere her tıklamayı tutardı).
    private func endStuckDrag() {
        guard dragStart != nil, NSEvent.pressedMouseButtons & 1 == 0 else { return }
        endDrag()
    }

    func finishAdjusting() {
        state.overlayAdjusting = false
    }
}

/// Ekran dışı pencerenin içi (§11.3). Alta yaslı katmanlar.
public struct SubtitleOverlayContent: View {
    let state: AppState
    let stack: SubtitleStack
    let mover: SubtitleOverlayController?

    /// - Parameter mover: Pencereyi taşıyan denetleyici; önizlemede nil.
    public init(state: AppState, stack: SubtitleStack, mover: SubtitleOverlayController?) {
        self.state = state
        self.stack = stack
        self.mover = mover
    }

    public var body: some View {
        GeometryReader { proxy in
            let scale = mover?.scale ?? proxy.size.height / 400
            ZStack(alignment: .bottom) {
                if state.overlayAdjusting { adjustFrame }
                lines(scale: scale)
                if state.overlayAdjusting {
                    handles
                    topBar
                        .padding(.top, min(mover?.chrome.hiddenTop ?? 0, max(0, proxy.size.height - 120)))
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
            .onPreferenceChange(OverlayTextFramesKey.self) { rects in
                MainActor.assumeIsolated { mover?.textRects = rects }
            }
        }
        .environment(\.locale, Locale(identifier: MainWindowView.interfaceLanguage(for: state.settings.targetLanguage)))
        .environment(\.layoutDirection, .leftToRight)
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if value.translation == .zero { mover?.beginDrag() } else { mover?.drag() }
            }
            .onEnded { _ in mover?.endDrag() }
    }

    private var adjustFrame: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return ZStack {
            shape.fill(Color.black.opacity(0.35))
            shape.strokeBorder(NinoColor.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
        }
        .contentShape(shape)
        .gesture(moveGesture)
    }

    /// Üst çubuk satırların üstünde çizilir ki ek alan kutusu "Bitti"yi örtmesin.
    private var topBar: some View {
            HStack(spacing: 12) {
                HText("home.overlay.instructions")
                    .font(.nino(.callout).weight(.semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                Button {
                    mover?.finishAdjusting()
                } label: {
                    HText("home.overlay.done")
                }
                .buttonStyle(.nino(.primary))
                .keyboardShortcut(.defaultAction)
                // Esc de kipten çıkarır.
                Button("") { mover?.finishAdjusting() }
                    .keyboardShortcut(.cancelAction)
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .contentShape(Rectangle())
            .gesture(moveGesture)
    }

    private var handles: some View {
        HStack {
            resizeGrip(.leading)
            Spacer()
            resizeGrip(.trailing)
        }
    }

    private func resizeGrip(_ side: HorizontalEdge) -> some View {
        Capsule()
            .fill(NinoColor.accent)
            .frame(width: 6, height: 48)
            .padding(.horizontal, 6)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { value in
                    if value.translation == .zero { mover?.beginDrag() } else { mover?.resize(edge: side) }
                }
                .onEnded { _ in mover?.endDrag() })
    }

    private func lines(scale: CGFloat) -> some View {
        let style = state.settings.style
        let band = style.backgroundShape == .band
        return VStack(spacing: 14 * scale) {
            ForEach(state.extraAreaTexts) { extra in
                ExtraAreaBox(extra.text, style: style, scale: scale)
                    .reportsOverlayTextFrame()
                    .frame(maxWidth: .infinity, alignment: extra.alignment.frameAlignment)
                    .gesture(moveGesture)
            }
            Spacer(minLength: 0)
            ForEach(stack.visibleLines.sorted { $0.rank > $1.rank }) { entry in
                line(entry, style: style, scale: scale)
                    .opacity(SubtitleStack.opacity(for: entry))
                    .gesture(moveGesture)
            }
        }
        .padding(.horizontal, band ? 0 : 24 * scale)
        .padding(.bottom, 8 * scale)
    }

    @ViewBuilder
    private func line(_ entry: SubtitleStack.StackedLine, style: SubtitleStyle, scale: CGFloat) -> some View {
        let isCurrent = entry.rank == 0
        let paragraph = entry.text.contains("\n\n")
        if style.theme != .classic && !paragraph {
            ThemedSubtitleLine(entry.text, style: style,
                               size: CGFloat(style.fontSize) * scale * (isCurrent ? 1 : 0.8), lineLimit: nil)
                .reportsOverlayTextFrame()
        } else {
            ClassicSubtitleLine(entry.text, style: style, scale: scale, isCurrent: isCurrent, isParagraph: paragraph)
                .reportsOverlayTextFrame()
                .frame(maxWidth: .infinity, alignment: paragraph ? .leading : .center)
        }
    }
}

extension ExtraAreaText.Alignment {
    var frameAlignment: Alignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

/// Görünen yazıların pencere içindeki yerleri (fare yalnız bunların üstünde tutar).
struct OverlayTextFramesKey: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value.append(contentsOf: nextValue()) }
}

extension View {
    /// Bu yazının yerini katman penceresine bildirir.
    func reportsOverlayTextFrame() -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: OverlayTextFramesKey.self, value: [proxy.frame(in: .global)])
        })
    }
}

/// Ayar kipinin üst çubuğunun yeri (panelin ekran dışında kalan üst kısmı kadar aşağı iner).
@Observable
final class OverlayChrome {
    var hiddenTop: CGFloat = 0
}
