import AppKit
import ApplicationServices

/// Ses ve parlaklık tuşlarını yakalar; böylece macOS'un göstergesi yerine yalnızca
/// Beacon'ınki görünür.
///
/// Gizlilik: olay dinleyici yalnızca "sistem tanımlı" (NX_SYSDEFINED) olaylara abone
/// olur; harf ve diğer tuşlar bu dinleyiciye hiç ulaşmaz. Hiçbir tuş kaydedilmez.
/// Erişilebilirlik izni gerekir.
final class MediaKeyInterceptor {
    /// (yukarı mı, ince adım mı)
    var onVolumeStep: ((Bool, Bool) -> Void)?
    var onMuteToggle: (() -> Void)?
    /// O an ses tuşlarını Beacon mı işlesin (ayar açık ve cihaz destekliyor).
    var canHandleVolume: () -> Bool = { false }
    var onBrightnessStep: ((Bool, Bool) -> Void)?
    var canHandleBrightness: () -> Bool = { false }

    private(set) var isRunning = false
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// NX_SYSDEFINED
    private static let systemDefinedType = CGEventType(rawValue: 14)!
    private enum KeyType: Int {
        case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7
    }

    static var hasPermission: Bool { AXIsProcessTrusted() }

    /// Erişilebilirlik iznini sistem penceresiyle ister (Beacon listeye eklenir).
    static func requestPermission() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// İzin yoksa false; sistem izin penceresini göstermek için bir kez sorar.
    @discardableResult
    func start() -> Bool {
        guard !isRunning else { return true }
        guard Self.hasPermission else {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            return false
        }
        let mask = CGEventMask(1) << CGEventMask(Self.systemDefinedType.rawValue)
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let interceptor = Unmanaged<MediaKeyInterceptor>.fromOpaque(context).takeUnretainedValue()
            // Dokunuş ana iş parçacığının çalışma döngüsüne eklenir; geri çağrı oradan gelir.
            nonisolated(unsafe) let event = event
            let swallow = MainActor.assumeIsolated { interceptor.handle(type: type, event: event) == nil }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }, userInfo: context) else { return false }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isRunning = true
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes) }
        tap = nil
        runLoopSource = nil
        isRunning = false
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // macOS dinleyiciyi yavaş bulursa kapatır; hemen yeniden aç.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard type == Self.systemDefinedType, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let data = ns.data1
        let keyCode = (data & 0xFFFF_0000) >> 16
        let isDown = ((data & 0xFF00) >> 8) == 0x0A
        guard let key = KeyType(rawValue: keyCode) else { return Unmanaged.passUnretained(event) }
        let fine = ns.modifierFlags.contains(.option) && ns.modifierFlags.contains(.shift)

        switch key {
        case .soundUp, .soundDown, .mute:
            guard canHandleVolume() else { return Unmanaged.passUnretained(event) }
            if isDown {
                if key == .mute { onMuteToggle?() } else { onVolumeStep?(key == .soundUp, fine) }
            }
            return nil
        case .brightnessUp, .brightnessDown:
            guard canHandleBrightness() else { return Unmanaged.passUnretained(event) }
            if isDown { onBrightnessStep?(key == .brightnessUp, fine) }
            return nil
        }
    }
}
