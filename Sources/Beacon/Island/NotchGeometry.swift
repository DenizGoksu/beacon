import AppKit

/// Adanın çizileceği ekran ve çentiğin ölçüleri.
struct NotchGeometry: Equatable {
    let screenFrame: CGRect
    let hasNotch: Bool
    /// Çentik yoksa menü çubuğu yüksekliğinde sanal bir çentik.
    let notchSize: CGSize

    init(screenFrame: CGRect, hasNotch: Bool, notchSize: CGSize) {
        self.screenFrame = screenFrame
        self.hasNotch = hasNotch
        self.notchSize = notchSize
    }

    init(screen: NSScreen) {
        screenFrame = screen.frame
        let top = screen.safeAreaInsets.top
        if top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            hasNotch = true
            let width = screen.frame.width - left.width - right.width
            notchSize = CGSize(width: max(120, width), height: top)
        } else if top > 0 {
            hasNotch = true
            notchSize = CGSize(width: 185, height: top)
        } else {
            hasNotch = false
            let menuBar = max(24, screen.frame.maxY - screen.visibleFrame.maxY)
            notchSize = CGSize(width: 185, height: min(menuBar, 32))
        }
    }

    /// Adanın gösterileceği ekran: çentikli ekran öncelikli; Apple'ın adası olan
    /// dahili ekrandan kaçınılır.
    static func preferredScreen(prefs: Preferences) -> NSScreen? {
        let candidates = NSScreen.screens.filter { !SystemIsland.shouldAvoid($0, mode: prefs.systemIslandMode) }
        if let notched = candidates.first(where: { $0.safeAreaInsets.top > 0 }) { return notched }
        guard prefs.showOnNonNotchDisplays else { return nil }
        if let main = NSScreen.main, candidates.contains(main) { return main }
        return candidates.first
    }
}

/// Apple'ın kendi Dynamic Island'ı (macOS 27, dokunmatik MacBook Pro).
enum SystemIsland {
    /// Delikli kamera + macOS 27: çentik alanı çok dar ya da hiç yok, ama üstte güvenli alan var.
    static func isPresent(on screen: NSScreen) -> Bool {
        guard #available(macOS 27, *), isBuiltIn(screen), screen.safeAreaInsets.top > 0 else { return false }
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return true }
        return screen.frame.width - left.width - right.width < 120
    }

    static func isBuiltIn(_ screen: NSScreen) -> Bool {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
        return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
    }

    static func shouldAvoid(_ screen: NSScreen, mode: SystemIslandMode) -> Bool {
        switch mode {
        case .automatic: return isPresent(on: screen)
        case .alwaysShow: return false
        case .hideOnBuiltIn: return isBuiltIn(screen)
        }
    }
}
