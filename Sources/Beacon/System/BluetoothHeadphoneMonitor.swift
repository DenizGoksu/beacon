import IOBluetooth

/// Bluetooth kulaklık bağlanıp ayrılınca haber verir.
///
/// Yalnızca bağlantı bildirimlerine abone olunur; hiçbir cihaza bağlanılmaz,
/// hiçbir veri gönderilmez.
final class BluetoothHeadphoneMonitor: NSObject {
    /// (ad, tür, cihaz)
    var onConnect: ((String, HeadphoneKind, IOBluetoothDevice) -> Void)?
    var onDisconnect: ((String) -> Void)?

    private(set) var isRunning = false
    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotifications: [IOBluetoothUserNotification] = []
    /// Başlarken zaten bağlı olan cihazlar için gelen bildirimler kart göstermesin.
    private var startedAt = Date.distantFuture

    func start() {
        guard !isRunning else { return }
        isRunning = true
        startedAt = Date()
        connectNotification = IOBluetoothDevice.register(forConnectNotifications: self,
                                                         selector: #selector(deviceConnected(_:device:)))
    }

    func stop() {
        connectNotification?.unregister()
        connectNotification = nil
        disconnectNotifications.forEach { $0.unregister() }
        disconnectNotifications.removeAll()
        isRunning = false
    }

    /// Ses cihazı mı (kulaklık, hoparlör): Bluetooth "Audio/Video" ana sınıfı.
    static func isAudioDevice(_ device: IOBluetoothDevice) -> Bool {
        device.deviceClassMajor == kBluetoothDeviceClassMajorAudio
    }

    @objc private func deviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard Self.isAudioDevice(device) else { return }
        if let disconnect = device.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:))) {
            disconnectNotifications.append(disconnect)
        }
        // Açılışta var olan bağlantılar için kart gösterme.
        guard Date().timeIntervalSince(startedAt) > 2 else { return }
        handleConnect(device)
    }

    private func handleConnect(_ device: IOBluetoothDevice) {
        let name = device.name ?? L.t("Kulaklık", "Headphones")
        onConnect?(name, HeadphoneKind(name: name), device)
    }

    @objc private func deviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        disconnectNotifications.removeAll { $0 === notification }
        guard Self.isAudioDevice(device) else { return }
        onDisconnect?(device.name ?? L.t("Kulaklık", "Headphones"))
    }
}
