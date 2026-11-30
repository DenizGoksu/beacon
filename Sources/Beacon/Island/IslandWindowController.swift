import OSLog
import AppKit
import Combine
import SwiftUI

/// Adanın penceresi: kenarsız, saydam, menü çubuğunun üzerinde, tüm masaüstlerinde.
final class IslandPanel: NSPanel {
    /// Yalnızca arama/not gibi yazı alanları için anahtar pencere olur.
    var allowsKey = false

    init() {
        super.init(contentRect: CGRect(origin: .zero, size: Design.windowSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar + 1
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// Fare tıklamalarını yalnızca adanın üzerindeyse yakalar; geri kalan alan
/// arkadaki uygulamalara geçer.
final class IslandHostingView: NSHostingView<IslandView> {
    /// Yalnızca bu dikdörtgen tıklanabilir (sol üst köken).
    weak var model: IslandViewModel?

    override func hitTest(_ point: NSPoint) -> NSView? {
        // SwiftUI koordinatları üstten başlar; NSView alttan.
        let flipped = CGPoint(x: point.x, y: bounds.height - point.y)
        guard let model, model.hoverRect().contains(flipped) else { return nil }
        return super.hitTest(point)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Adanın penceresini, fare izlemeyi, kısayolları ve ekran değişikliklerini yönetir.
final class IslandWindowController {
    let model: IslandViewModel
    private let panel = IslandPanel()
    private let prefs: Preferences
    private var hostingView: IslandHostingView?
    private var mouseMonitors: [Any] = []
    private var keyMonitor: Any?
    private var dragTimer: Timer?
    private var cancellables: Set<AnyCancellable> = []
    private let searchHotkey = GlobalHotkey(id: 1)
    private let clipboardHotkey = GlobalHotkey(id: 2)
    private let assistantHotkey = GlobalHotkey(id: 3)
    private var lastDragChangeCount = NSPasteboard(name: .drag).changeCount

    init(player: NowPlayingService, activities: ActivityCenter, prefs: Preferences, features: Features) {
        self.prefs = prefs
        let screen = NotchGeometry.preferredScreen(prefs: prefs) ?? NSScreen.main
        let geometry = screen.map(NotchGeometry.init(screen:))
            ?? NotchGeometry(screenFrame: CGRect(origin: .zero, size: CGSize(width: 1440, height: 900)), hasNotch: false,
                             notchSize: CGSize(width: 185, height: 32))
        model = IslandViewModel(geometry: geometry, player: player, activities: activities, prefs: prefs, features: features)

        let host = IslandHostingView(rootView: IslandView(model: model, player: player, activities: activities, prefs: prefs))
        host.model = model
        host.frame = CGRect(origin: .zero, size: Design.windowSize)
        host.sizingOptions = []
        panel.contentView = host
        hostingView = host

        model.onRequestKeyboard = { [weak self] in self?.makeKey() }
        model.onReleaseKeyboard = { [weak self] in self?.resignKey() }
    }

    func show() {
        positionPanel()
        panel.orderFrontRegardless()
        installMonitors()
        observeScreens()
        bindHotkeys()
    }

    var onOpenSettings: (() -> Void)? {
        get { model.onOpenSettings }
        set { model.onOpenSettings = newValue }
    }

    // MARK: Konum

    private func positionPanel() {
        guard let screen = NotchGeometry.preferredScreen(prefs: prefs) else {
            panel.orderOut(nil)
            return
        }
        model.update(geometry: NotchGeometry(screen: screen))
        let frame = screen.frame
        let origin = CGPoint(x: frame.midX - Design.windowSize.width / 2, y: frame.maxY - Design.windowSize.height)
        panel.setFrame(CGRect(origin: origin, size: Design.windowSize), display: true)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func observeScreens() {
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.positionPanel() }
            .store(in: &cancellables)
        prefs.$systemIslandMode.combineLatest(prefs.$showOnNonNotchDisplays)
            .dropFirst()
            .sink { [weak self] _, _ in DispatchQueue.main.async { self?.positionPanel() } }
            .store(in: &cancellables)
    }

    // MARK: Fare

    private func installMonitors() {
        guard mouseMonitors.isEmpty else { return }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.handleMouse(type, local: false) }
        }) { mouseMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.handleMouse(type, local: true) }
            return event
        }) { mouseMonitors.append(local) }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Yerel izleyici her zaman ana iş parçacığında çağrılır.
            nonisolated(unsafe) let event = event
            let consumed = MainActor.assumeIsolated { self?.handleKey(event) ?? false }
            return consumed ? nil : event
        }
    }

    private func handleMouse(_ type: NSEvent.EventType, local: Bool) {
        let location = NSEvent.mouseLocation
        let inside = isInside(location)
        switch type {
        case .leftMouseDragged:
            // Dosya sürükleniyorsa raf için ada açılır.
            let dragBoard = NSPasteboard(name: .drag)
            let isFileDrag = dragBoard.changeCount != lastDragChangeCount
                && (dragBoard.types?.contains(.fileURL) ?? false)
            model.setFileDragging(isFileDrag && inside)
            if !inside { model.setHovering(false) }
        case .leftMouseUp:
            lastDragChangeCount = NSPasteboard(name: .drag).changeCount
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.model.setFileDragging(false) }
        case .leftMouseDown:
            if !inside && !local {
                model.setEditing(false)
                model.collapse()
            }
        default:
            model.setHovering(inside)
        }
    }

    private func isInside(_ screenPoint: CGPoint) -> Bool {
        guard panel.isVisible else { return false }
        let frame = panel.frame
        let local = CGPoint(x: screenPoint.x - frame.minX, y: frame.maxY - screenPoint.y)
        var rect = model.hoverRect()
        // Kapalıyken çentiğin hemen üst kenarı da sayılır (fare ekranın tepesine dayanınca).
        if model.state == .closed { rect = rect.insetBy(dx: -4, dy: 0).union(CGRect(x: rect.minX, y: -2, width: rect.width, height: 4)) }
        return rect.contains(local)
    }

    /// true: tuş Beacon tarafından kullanıldı, uygulamaya iletilmez.
    private func handleKey(_ event: NSEvent) -> Bool {
        guard panel.isKeyWindow else { return false }
        let search = model.features.search
        switch Int(event.keyCode) {
        case 53: // esc
            if model.visibleTab == .search { model.finishSearch() } else {
                model.setEditing(false)
                model.collapse()
            }
            return true
        case 125 where model.visibleTab == .search: // ↓
            search.moveSelection(1)
            return true
        case 126 where model.visibleTab == .search: // ↑
            search.moveSelection(-1)
            return true
        default:
            return false
        }
    }

    // MARK: Klavye

    private func makeKey() {
        panel.allowsKey = true
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    private func resignKey() {
        guard panel.allowsKey else { return }
        panel.allowsKey = false
        panel.resignKey()
        // Önceki uygulamaya dön; Beacon menü çubuğu uygulamasıdır.
        NSApp.hide(nil)
        panel.orderFrontRegardless()
    }

    // MARK: Kısayollar

    /// Kısayolu kaydeder; başka bir uygulama kullanıyorsa günlüğe yazar.
    private func register(_ hotkey: GlobalHotkey?, _ combo: HotkeyCombo?, name: String, title: String) {
        guard let hotkey else { return }
        let ok = hotkey.register(combo)
        if combo != nil {
            Self.log.notice("\(name, privacy: .public) kısayolu \(title, privacy: .public): \(ok ? "kaydedildi" : "kaydedilemedi (başka uygulama kullanıyor olabilir)", privacy: .public)")
        }
    }

    private static let log = Logger(subsystem: "dev.denizgoksu.Beacon", category: "hotkey")

    private func bindHotkeys() {
        searchHotkey.onPress = { [weak self] in self?.model.beginSearch() }
        clipboardHotkey.onPress = { [weak self] in self?.model.toggleClipboard() }
        assistantHotkey.onPress = { [weak self] in self?.model.toggleAssistant() }
        prefs.$searchHotkey.combineLatest(prefs.$searchEnabled)
            .sink { [weak self] key, enabled in self?.register(self?.searchHotkey, enabled ? key.combo : nil, name: "arama", title: key.title) }
            .store(in: &cancellables)
        prefs.$clipboardHotkey.combineLatest(prefs.$historyEnabled)
            .sink { [weak self] key, enabled in self?.register(self?.clipboardHotkey, enabled ? key.combo : nil, name: "pano", title: key.title) }
            .store(in: &cancellables)
        prefs.$assistantHotkey.combineLatest(prefs.$assistantEnabled)
            .sink { [weak self] key, enabled in self?.register(self?.assistantHotkey, enabled ? key.combo : nil, name: "asistan", title: key.title) }
            .store(in: &cancellables)
    }
}
