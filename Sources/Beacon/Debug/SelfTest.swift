import AppKit

/// `--self-test`: servislerin bu Mac'te çalışıp çalışmadığını hızlıca dener.
/// Hiçbir ayarı değiştirmez; yalnızca okur ve sonucu terminale yazar.
enum SelfTest {
    static func run() {
        let prefs = Preferences.shared
        let activities = ActivityCenter(prefs: prefs)
        func line(_ ok: Bool, _ text: String) { print(ok ? "✓" : "✗", text) }

        line(true, "Beacon \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "geliştirme")")
        line(!NSScreen.screens.isEmpty, "Ekranlar: " + NSScreen.screens.map {
            let geometry = NotchGeometry(screen: $0)
            return "\(Int($0.frame.width))×\(Int($0.frame.height)) çentik=\(geometry.hasNotch) \(Int(geometry.notchSize.width))×\(Int(geometry.notchSize.height))"
        }.joined(separator: ", "))
        line(true, "Üst güvenli alan: " + NSScreen.screens.map { "\(Int($0.safeAreaInsets.top))" }.joined(separator: ", "))
        line(true, "Mikrofon kullanımda: \(MediaUsageMonitor.microphoneInUse()), kamera kullanımda: \(MediaUsageMonitor.cameraInUse())")
        line(true, "Ses çıkışı: \(activities.outputDescription), ayarlanabilir=\(activities.canSetVolume)")
        let brightness = activities.readBrightnessForSelfTest()
        line(brightness != nil, "Parlaklık: " + (brightness.map { String(format: "%.2f", $0) } ?? "okunamadı (yardımcı servis)"))
        line(MediaKeyInterceptor.hasPermission, "Erişilebilirlik izni: \(MediaKeyInterceptor.hasPermission)")
        for source in PlayerSource.allCases {
            line(true, "\(source.displayName): kurulu=\(source.isInstalled) açık=\(source.isRunning)")
        }
        let downloads = DownloadMonitor.defaultFolder
        let names = downloads.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        let airDrops = names.filter { AirDropMonitor.hasAirDropTag(downloads!.appendingPathComponent($0)) }
        line(!names.isEmpty, "İndirilenler: \(downloads?.path ?? "yok"), \(names.count) öğe okunabildi, AirDrop etiketli: \(airDrops.count)")
        line(Calculator.evaluate("128*3,5") == 448, "Hesap makinesi: 128*3,5 = \(Calculator.evaluate("128*3,5").map(Calculator.format) ?? "?")")
    }
}
