import Foundation
import IOKit.ps

struct BatteryState: Equatable, Sendable {
    /// Yüzde (0…100).
    let level: Int
    let isCharging: Bool
    /// Adaptöre bağlı mı (dolu ve şarj etmiyor olabilir).
    let onPower: Bool
}

/// Şarj takılıp çıkarılınca ve pil azalınca haber verir.
final class PowerMonitor {
    var onPowerChange: ((BatteryState) -> Void)?
    var onLowBattery: ((BatteryState) -> Void)?

    private(set) var state: BatteryState?
    private var runLoopSource: CFRunLoopSource?
    /// Her eşik (20, 10, 5) şarj takılana kadar bir kez uyarır.
    private var warnedThresholds: Set<Int> = []
    private static let thresholds = [20, 10, 5]

    func start() {
        guard runLoopSource == nil else { return }
        state = Self.read()
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.changed() }
        }, context)?.takeRetainedValue() else { return }
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }

    func stop() {
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .defaultMode) }
        runLoopSource = nil
    }

    private func changed() {
        guard let new = Self.read() else { return }
        let old = state
        state = new
        if let old, old.onPower != new.onPower {
            if new.onPower { warnedThresholds.removeAll() }
            onPowerChange?(new)
        }
        guard !new.onPower else { return }
        for threshold in Self.thresholds where new.level <= threshold && !warnedThresholds.contains(threshold) {
            warnedThresholds.formUnion(Self.thresholds.filter { $0 >= threshold })
            onLowBattery?(new)
            break
        }
    }

    /// Dahili pilin durumu; masaüstü Mac'lerde nil.
    static func read() -> BatteryState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = description[kIOPSCurrentCapacityKey] as? Int else { continue }
            let max = description[kIOPSMaxCapacityKey] as? Int ?? 100
            let level = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            let onPower = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return BatteryState(level: level.clamped(to: 0...100), isCharging: charging, onPower: onPower)
        }
        return nil
    }
}
