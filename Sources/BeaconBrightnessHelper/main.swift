import CoreGraphics
import CryptoKit
import Foundation
import Security

/// Beacon'ın kum havuzu dışındaki küçük yardımcısı. Yalnızca üç iş yapar:
/// dahili ekran parlaklığını okumak/ayarlamak ve bağlı kulaklıkların pil
/// yüzdelerini okumak. Ağ erişimi yoktur, dosya yazmaz.
///
/// Güvenlik: bağlantı, yalnızca bu yardımcıyla aynı sertifikayla imzalanmış
/// `dev.denizgoksu.Beacon` uygulamasından kabul edilir (macOS imzayı çekirdek
/// düzeyinde doğrular). İmza bilgisi okunamazsa hiçbir bağlantı kabul edilmez.
@objc(BeaconBrightnessHelperProtocol)
protocol BrightnessHelperProtocol {
    func currentBrightness(reply: @escaping @Sendable (NSNumber?) -> Void)
    func setBrightness(_ value: Double, reply: @escaping @Sendable (Bool) -> Void)
    func headphoneBatteries(reply: @escaping @Sendable ([String: [String: NSNumber]]) -> Void)
}

// MARK: Parlaklık (DisplayServices, Apple'ın Denetim Merkezi'nin kullandığı çerçeve)

enum Brightness {
    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32

    nonisolated(unsafe) private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let getter: Getter? = handle.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Getter.self) }
    private static let setter: Setter? = handle.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Setter.self) }

    static var builtInDisplay: CGDirectDisplayID? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0, count < 32 else { return nil }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static func get() -> Float? {
        guard let getter, let display = builtInDisplay else { return nil }
        var value: Float = 0
        guard getter(display, &value) == 0, value.isFinite else { return nil }
        return min(max(value, 0), 1)
    }

    static func set(_ value: Double) -> Bool {
        guard let setter, let display = builtInDisplay, value.isFinite else { return false }
        return setter(display, Float(min(max(value, 0), 1))) == 0
    }
}

// MARK: Kulaklık pilleri (system_profiler)

enum HeadphoneReport {
    private static let queue = DispatchQueue(label: "dev.denizgoksu.Beacon.BrightnessHelper.bluetooth")
    nonisolated(unsafe) private static var cache: (date: Date, report: [String: [String: NSNumber]])?

    static func fetch(_ completion: @escaping @Sendable ([String: [String: NSNumber]]) -> Void) {
        queue.async {
            if let cache, Date().timeIntervalSince(cache.date) < 8 { return completion(cache.report) }
            let report = read()
            cache = (Date(), report)
            completion(report)
        }
    }

    private static func read() -> [String: [String: NSNumber]] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return [:] }
        // En fazla 10 saniye beklenir; takılırsa sonlandırılır.
        let deadline = DispatchTime.now() + 10
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        if done.wait(timeout: deadline) == .timedOut { process.terminate(); return [:] }
        guard data.count < 4_000_000,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return [:] }

        var report: [String: [String: NSNumber]] = [:]
        for section in sections {
            for list in [section["device_connected"], section["devices_connected"]] {
                guard let devices = list as? [[String: Any]] else { continue }
                for wrapper in devices {
                    for (_, value) in wrapper {
                        guard let info = value as? [String: Any], let address = info["device_address"] as? String else { continue }
                        var levels: [String: NSNumber] = [:]
                        let keys = ["left": "device_batteryLevelLeft", "right": "device_batteryLevelRight",
                                    "case": "device_batteryLevelCase", "single": "device_batteryLevelMain"]
                        for (name, key) in keys {
                            if let percent = parsePercent(info[key]) { levels[name] = NSNumber(value: percent) }
                        }
                        if !levels.isEmpty { report[String(address.prefix(32))] = levels }
                    }
                }
            }
        }
        return report
    }

    /// "80%" → 80; geçersizse nil.
    private static func parsePercent(_ value: Any?) -> Int? {
        guard let text = value as? String,
              let number = Int(text.trimmingCharacters(in: CharacterSet(charactersIn: "% "))),
              (0...100).contains(number) else { return nil }
        return number
    }
}

// MARK: Servis

final class HelperService: NSObject, BrightnessHelperProtocol {
    func currentBrightness(reply: @escaping @Sendable (NSNumber?) -> Void) {
        reply(Brightness.get().map { NSNumber(value: $0) })
    }

    func setBrightness(_ value: Double, reply: @escaping @Sendable (Bool) -> Void) {
        reply(Brightness.set(value))
    }

    func headphoneBatteries(reply: @escaping @Sendable ([String: [String: NSNumber]]) -> Void) {
        HeadphoneReport.fetch(reply)
    }
}

/// Bağlanan uygulamadan beklenen imza: bu yardımcıyla aynı ekip (Developer ID),
/// aynı yerel sertifika ya da (ad-hoc imzada) içeren uygulamanın tam imza özeti.
/// Ayrıca macOS, uygulamaya gömülü XPC servisine yalnızca o uygulamanın bağlanmasına izin verir.
enum CallerRequirement {
    static func make() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return nil }
        let identifier = "identifier \"dev.denizgoksu.Beacon\""
        if let team = dict[kSecCodeInfoTeamIdentifier as String] as? String,
           team.range(of: "^[A-Z0-9]{10}$", options: .regularExpression) != nil {
            return "\(identifier) and anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
        }
        // Ekipsiz yerel sertifika: yaprak sertifikanın SHA-1 özeti eşleşmeli.
        if let certificates = dict[kSecCodeInfoCertificates as String] as? [SecCertificate], let leaf = certificates.first {
            let data = SecCertificateCopyData(leaf) as Data
            // Kod imzası gereksinim dili sertifikaları SHA-1 ile tanımlar (güvenlik amacı değil, kimlik).
            let hex = Insecure.SHA1.hash(data: data).map { String(format: "%02X", $0) }.joined()
            return "\(identifier) and certificate leaf = H\"\(hex)\""
        }
        // Geçici (ad-hoc) imza: yalnızca bu yardımcıyı içeren uygulamanın tam imza
        // özeti (cdhash) kabul edilir. Uygulama değişirse özet de değişir.
        return parentAppCDHash().map { "\(identifier) and cdhash H\"\($0)\"" }
    }

    /// Beacon.app/Contents/XPCServices/<yardımcı>.xpc → Beacon.app
    private static func parentAppCDHash() -> String? {
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard app.pathExtension == "app" else { return nil }
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &staticCode) == errSecSuccess, let staticCode,
              SecStaticCodeCheckValidity(staticCode, [], nil) == errSecSuccess else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, [], &info) == errSecSuccess,
              let dict = info as? [String: Any], let unique = dict[kSecCodeInfoUnique as String] as? Data else { return nil }
        return unique.map { String(format: "%02x", $0) }.joined()
    }
}

final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    private let requirement = CallerRequirement.make()

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // İmza bilinmiyorsa (imzasız derleme) hiçbir bağlantı kabul edilmez.
        guard let requirement else { return false }
        connection.setCodeSigningRequirement(requirement)
        connection.exportedInterface = NSXPCInterface(with: (any BrightnessHelperProtocol).self)
        connection.exportedObject = HelperService()
        connection.resume()
        return true
    }
}

let delegate = ListenerDelegate()
let listener = NSXPCListener.service()
listener.delegate = delegate
listener.resume()
