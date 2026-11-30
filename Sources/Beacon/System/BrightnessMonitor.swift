import Foundation

/// Yardımcı servisle (XPC) konuşulan arayüz. Servis tarafında aynı adlı
/// Objective-C protokolü vardır; seçici adları birebir aynı olmalıdır.
@objc(BeaconBrightnessHelperProtocol)
nonisolated protocol BrightnessHelperProtocol {
    /// Dahili ekran parlaklığı (0…1); okunamazsa nil.
    func currentBrightness(reply: @escaping @Sendable (NSNumber?) -> Void)
    func setBrightness(_ value: Double, reply: @escaping @Sendable (Bool) -> Void)
    /// Bluetooth adresine göre {"left","right","case","single"} yüzdeleri.
    func headphoneBatteries(reply: @escaping @Sendable ([String: [String: NSNumber]]) -> Void)
}

/// Yardımcı servis bağlantısı. Yalnızca uygulama paketindeki servise bağlanılır.
enum BrightnessHelperConnection {
    static let serviceName = "dev.denizgoksu.Beacon.BrightnessHelper"

    static func make(onInvalidate: @escaping @MainActor () -> Void) -> NSXPCConnection {
        let connection = NSXPCConnection(serviceName: serviceName)
        connection.remoteObjectInterface = NSXPCInterface(with: (any BrightnessHelperProtocol).self)
        let reset: @Sendable () -> Void = { DispatchQueue.main.async { onInvalidate() } }
        connection.invalidationHandler = reset
        connection.interruptionHandler = reset
        connection.resume()
        return connection
    }
}

/// Dahili ekran parlaklığını izler ve ayarlar.
///
/// Kum havuzundaki uygulama parlaklığı okuyamaz; bu iş, yalnızca bu iki işlemi yapan
/// küçük yardımcı servise bırakılır. Servis yalnızca Beacon ile aynı imzaya sahip
/// uygulamaların bağlantısını kabul eder.
final class BrightnessMonitor {
    var onChange: ((Float) -> Void)?

    private(set) var isAvailable = false
    private(set) var level: Float = 0
    private var connection: NSXPCConnection?
    private var timer: Timer?
    private var readInFlight = false

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        connection?.invalidate()
        connection = nil
    }

    /// Parlaklık tuşları için: 1/16 adım; ⌥⇧ ile 1/64.
    func step(up: Bool, fine: Bool) {
        guard isAvailable, let proxy = proxy(errorHandler: nil) else { return }
        let increment: Float = fine ? 1 / 64 : 1 / 16
        let target = (((level + (up ? increment : -increment)) / increment).rounded() * increment).clamped(to: 0...1)
        level = target
        onChange?(target)
        proxy.setBrightness(Double(target)) { _ in }
    }

    /// Açılışta kendi kendini sınamak için (`--self-test`).
    func readSynchronously(timeout: Double) -> Float? {
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: Float?
        guard let proxy = proxy(errorHandler: { semaphore.signal() }) else { return nil }
        proxy.currentBrightness { value in
            result = value?.floatValue
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + timeout)
        return result
    }

    private func poll() {
        guard !readInFlight, let proxy = proxy(errorHandler: { [weak self] in
            DispatchQueue.main.async { self?.readInFlight = false }
        }) else { return }
        readInFlight = true
        proxy.currentBrightness { [weak self] value in
            let reading = value?.floatValue
            DispatchQueue.main.async {
                guard let self else { return }
                self.readInFlight = false
                guard let reading, reading.isFinite else {
                    self.isAvailable = false
                    return
                }
                let first = !self.isAvailable
                self.isAvailable = true
                let changed = abs(reading - self.level) > 0.004
                self.level = reading
                if changed, !first { self.onChange?(reading) }
            }
        }
    }

    private func proxy(errorHandler: (@Sendable () -> Void)?) -> (any BrightnessHelperProtocol)? {
        let connection = self.connection ?? BrightnessHelperConnection.make { [weak self] in self?.connection = nil }
        self.connection = connection
        return connection.remoteObjectProxyWithErrorHandler(offMain { _ in errorHandler?() }) as? any BrightnessHelperProtocol
    }
}
