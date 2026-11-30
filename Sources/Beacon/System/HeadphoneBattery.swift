import Foundation
import IOBluetooth

/// Kulaklık türü; adından tahmin edilir.
enum HeadphoneKind: Equatable, Sendable {
    case airPods, airPodsPro, airPodsMax, beats, generic

    init(name: String) {
        let lower = name.lowercased()
        if lower.contains("airpods max") { self = .airPodsMax }
        else if lower.contains("airpods pro") { self = .airPodsPro }
        else if lower.contains("airpods") { self = .airPods }
        else if lower.contains("beats") || lower.contains("powerbeats") { self = .beats }
        else { self = .generic }
    }

    var symbol: String {
        switch self {
        case .airPods: return "airpods"
        case .airPodsPro: return "airpodspro"
        case .airPodsMax: return "airpodsmax"
        case .beats: return "beats.headphones"
        case .generic: return "headphones"
        }
    }

    /// Sol/sağ/kutu ayrı pillere sahip mi.
    var hasBuds: Bool { self == .airPods || self == .airPodsPro || self == .beats }
}

/// Kulaklık pil seviyeleri (yüzde). Bilinmeyenler nil.
struct HeadphoneBatteryLevels: Equatable, Sendable {
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    var single: Int?

    var knownCount: Int { [left, right, caseLevel, single].compactMap { $0 }.count }
    var isEmpty: Bool { knownCount == 0 }

    /// Eksik değerleri diğer kaynaktan tamamlar.
    func filling(from other: HeadphoneBatteryLevels?) -> HeadphoneBatteryLevels {
        guard let other else { return self }
        return HeadphoneBatteryLevels(left: left ?? other.left, right: right ?? other.right,
                                      caseLevel: caseLevel ?? other.caseLevel, single: single ?? other.single)
    }

    nonisolated static func valid(_ value: Int?) -> Int? {
        guard let value, (1...100).contains(value) else { return nil }
        return value
    }
}

/// Bağlı Bluetooth kulaklığın pil seviyelerini IOBluetooth'tan okur.
///
/// macOS yalnızca kulakta ya da kutu dışında olan kulaklığın seviyesini verir;
/// kutu ve diğer kulaklık için yardımcı servisin `system_profiler` raporu kullanılır.
enum HeadphoneBattery {
    private static let keys = (left: "batteryPercentLeft", right: "batteryPercentRight",
                               caseLevel: "batteryPercentCase", single: "batteryPercentSingle")

    static func levels(of device: IOBluetoothDevice) -> HeadphoneBatteryLevels? {
        // Belgelenmemiş özellikler: yalnızca nesne yanıt veriyorsa okunur, yoksa
        // value(forKey:) istisna fırlatıp uygulamayı kapatabilirdi.
        func read(_ key: String) -> Int? {
            guard device.responds(to: NSSelectorFromString(key)) else { return nil }
            return HeadphoneBatteryLevels.valid((device.value(forKey: key) as? NSNumber)?.intValue)
        }
        let levels = HeadphoneBatteryLevels(left: read(keys.left), right: read(keys.right),
                                            caseLevel: read(keys.caseLevel), single: read(keys.single))
        return levels.isEmpty ? nil : levels
    }

    static func connectedDevice(forAudioDeviceNamed name: String) -> IOBluetoothDevice? {
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return devices.first { $0.isConnected() && $0.name == name }
            ?? devices.first { $0.isConnected() && BluetoothHeadphoneMonitor.isAudioDevice($0) }
    }

    static func levels(forAudioDeviceNamed name: String) -> HeadphoneBatteryLevels? {
        connectedDevice(forAudioDeviceNamed: name).flatMap(levels(of:))
    }
}

/// Yardımcı servisten (kum havuzu dışında) `system_profiler` pil raporunu ister.
enum HeadphoneBatteryReport {
    private static var connection: NSXPCConnection?

    /// Bluetooth adresine göre seviyeleri döndürür (ör. "aa-bb-cc-dd-ee-ff").
    static func fetch(address: String, completion: @escaping @MainActor (HeadphoneBatteryLevels?) -> Void) {
        let normalized = normalize(address)
        guard let proxy = helper(errorHandler: { DispatchQueue.main.async { completion(nil) } }) else {
            completion(nil)
            return
        }
        proxy.headphoneBatteries { report in
            let entry = report.first { normalize($0.key) == normalized }?.value
            let levels = entry.map { values in
                HeadphoneBatteryLevels(left: HeadphoneBatteryLevels.valid(values["left"]?.intValue),
                                       right: HeadphoneBatteryLevels.valid(values["right"]?.intValue),
                                       caseLevel: HeadphoneBatteryLevels.valid(values["case"]?.intValue),
                                       single: HeadphoneBatteryLevels.valid(values["single"]?.intValue))
            }
            DispatchQueue.main.async { completion(levels?.isEmpty == false ? levels : nil) }
        }
    }

    nonisolated static func normalize(_ address: String) -> String {
        address.lowercased().replacingOccurrences(of: ":", with: "-")
    }

    private static func helper(errorHandler: @escaping @Sendable () -> Void) -> (any BrightnessHelperProtocol)? {
        let connection = self.connection ?? BrightnessHelperConnection.make { self.connection = nil }
        self.connection = connection
        return connection.remoteObjectProxyWithErrorHandler(offMain { _ in errorHandler() }) as? any BrightnessHelperProtocol
    }
}
