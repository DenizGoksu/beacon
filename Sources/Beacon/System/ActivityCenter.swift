import AppKit
import Combine
import IOBluetooth
import SwiftUI

/// AirDrop ile gelen dosya(lar): "iniyor" → "indi" → kart açılır.
struct AirDropTransfer: Equatable {
    enum Phase: Equatable { case receiving, done, expanded }
    var files: [URL]
    var fraction: Double
    var phase: Phase
}

/// Müzik sekmesinde gösterilen bağlı kulaklık bilgisi.
struct HeadphoneStatus: Equatable {
    let name: String
    let kind: HeadphoneKind
    let battery: HeadphoneBatteryLevels
}

/// Adada kısa süreliğine beliren bir olay.
enum Activity: Equatable {
    case volume(level: Float, muted: Bool, symbol: String)
    case brightness(level: Float)
    case battery(BatteryState)
    case lowBattery(BatteryState)
    case headphones(name: String, kind: HeadphoneKind, connected: Bool, battery: HeadphoneBatteryLevels?)
    case meetingSoon(CalendarEvent)
    case trackChanged(Track)
    case mediaInUse(MediaUsageMonitor.Kind)
    case download(name: String, fraction: Double, finished: Bool)
    case timerFinished(PomodoroTimer.Mode)
    case audioOutput(name: String, symbol: String)
    case airDrop(AirDropTransfer)
    case live(LiveActivity)

    /// Aynı türdeki olaylar birbirinin yerini yumuşakça alır; tür değişince "pop" yapılır.
    var kind: String {
        switch self {
        case .volume: return "volume"
        case .brightness: return "brightness"
        case .battery: return "battery"
        case .lowBattery: return "lowBattery"
        case .headphones: return "headphones"
        case .meetingSoon: return "meeting"
        case .trackChanged: return "track"
        case .mediaInUse: return "media"
        case .download: return "download"
        case .timerFinished: return "timer"
        case .audioOutput: return "output"
        case .airDrop: return "airDrop"
        case .live(let live): return "live-\(live.id)"
        }
    }

    /// Kaç saniye görünür kalacağı.
    var duration: Double {
        switch self {
        case .volume, .brightness: return 1.6
        case .battery: return 2.4
        case .lowBattery: return 4
        case .headphones: return 4
        case .meetingSoon: return 10
        case .trackChanged: return Preferences.shared.trackCardDuration
        case .mediaInUse: return 2.4
        case .download(_, _, let finished): return finished ? 3 : 2.5
        case .timerFinished: return 8
        case .audioOutput: return 2.6
        case .airDrop(let transfer): return transfer.phase == .receiving ? 6 : 8
        case .live(let live): return live.finished ? 3 : 4
        }
    }

    /// Çentiğin altına doğru uzayan büyük kart mı.
    var isTall: Bool {
        switch self {
        case .headphones, .meetingSoon, .timerFinished, .audioOutput, .trackChanged, .live: return true
        case .airDrop(let transfer): return transfer.phase == .expanded
        default: return false
        }
    }

    /// Üzerinde düğme olan kart; fare üzerindeyken kapanmaz.
    var isInteractive: Bool {
        switch self {
        case .meetingSoon, .timerFinished: return true
        case .airDrop(let transfer): return transfer.phase == .expanded
        default: return false
        }
    }

    var tallWidth: CGFloat { Design.activityTallWidth }

    /// Kartın arkasındaki hafif renkli parıltı.
    var glow: Color? {
        switch self {
        case .battery(let state): return state.onPower ? Design.charging : nil
        case .lowBattery: return Design.warning
        case .meetingSoon: return Design.join
        case .mediaInUse(let kind): return kind == .camera ? Design.charging : .orange
        case .download, .airDrop: return Design.download
        case .timerFinished(let mode): return mode == .work ? Design.focus : Design.rest
        case .live(let live): return live.tint.color
        default: return nil
        }
    }
}

/// Sistem olaylarını dinler ve adada hangi kartın görüneceğine karar verir.
final class ActivityCenter: ObservableObject {
    @Published private(set) var current: Activity?
    /// Erişilebilirlik izni (sistem göstergesini gizlemek için).
    @Published private(set) var keyPermission = MediaKeyInterceptor.hasPermission
    @Published private(set) var headphoneStatus: HeadphoneStatus?
    private var headphoneRefreshedAt: Date?

    private let prefs: Preferences
    private let audio = AudioOutputMonitor()
    private let power = PowerMonitor()
    private let keys = MediaKeyInterceptor()
    private let bluetooth = BluetoothHeadphoneMonitor()
    private let brightness = BrightnessMonitor()
    private let mediaUsage = MediaUsageMonitor()
    private var permissionTimer: Timer?
    private var dismissWork: DispatchWorkItem?
    private var outputWork: DispatchWorkItem?
    private var recentAirDrops: [URL: Date] = [:]
    private var airDropExpandWork: DispatchWorkItem?
    /// Fare kartın üzerindeyse kart kapanmaz.
    private var isHeld = false
    private var cancellables: Set<AnyCancellable> = []

    /// Kamera aynası açık mı (kendi kameramız için uyarı çıkmasın).
    var isMirrorRunning: () -> Bool = { false }

    init(prefs: Preferences) {
        self.prefs = prefs
    }

    // MARK: Yaşam döngüsü

    func start() {
        audio.onVolumeChange = { [weak self] level, muted in
            guard let self, self.prefs.showVolumeActivity else { return }
            self.show(.volume(level: level, muted: muted, symbol: Self.volumeSymbol(level: level, muted: muted)))
        }
        audio.onDeviceChange = { [weak self] device in
            self?.scheduleOutputCard(for: device)
            self?.refreshHeadphoneStatus()
        }
        audio.start()

        power.onPowerChange = { [weak self] state in
            guard let self, self.prefs.showPowerActivity else { return }
            self.show(.battery(state))
        }
        power.onLowBattery = { [weak self] state in
            guard let self, self.prefs.showPowerActivity else { return }
            self.show(.lowBattery(state))
        }
        power.start()

        brightness.onChange = { [weak self] level in
            guard let self, self.prefs.showBrightnessActivity else { return }
            self.show(.brightness(level: level))
        }
        brightness.start()

        bluetooth.onConnect = { [weak self] name, _, device in
            guard let self, self.prefs.showHeadphoneActivity else { return }
            self.showBluetoothDevice(device, connected: true, displayName: name)
        }
        bluetooth.onDisconnect = { [weak self] name in
            guard let self, self.prefs.showHeadphoneActivity else { return }
            self.show(.headphones(name: name, kind: HeadphoneKind(name: name), connected: false, battery: nil))
            self.refreshHeadphoneStatus()
        }
        prefs.$showHeadphoneActivity
            .sink { [weak self] enabled in
                if enabled { self?.bluetooth.start() } else { self?.bluetooth.stop() }
            }
            .store(in: &cancellables)

        mediaUsage.ignoreCamera = { [weak self] in self?.isMirrorRunning() ?? false }
        mediaUsage.onStart = { [weak self] kind in
            guard let self, self.prefs.showMediaInUseActivity else { return }
            self.show(.mediaInUse(kind))
        }
        prefs.$showMediaInUseActivity
            .sink { [weak self] enabled in
                if enabled { self?.mediaUsage.start() } else { self?.mediaUsage.stop() }
            }
            .store(in: &cancellables)

        keys.canHandleVolume = { [weak self] in
            guard let self else { return false }
            return self.prefs.replaceVolumeHUD && self.audio.canSetVolume
        }
        keys.onVolumeStep = { [weak self] up, fine in self?.audio.step(up: up, fine: fine) }
        keys.onMuteToggle = { [weak self] in self?.audio.toggleMute() }
        keys.canHandleBrightness = { [weak self] in
            guard let self else { return false }
            return self.prefs.replaceBrightnessHUD && self.brightness.isAvailable
        }
        keys.onBrightnessStep = { [weak self] up, fine in self?.brightness.step(up: up, fine: fine) }
        prefs.$replaceVolumeHUD.combineLatest(prefs.$replaceBrightnessHUD)
            .map { $0 || $1 }
            .removeDuplicates()
            .sink { [weak self] enabled in self?.setKeyInterception(enabled) }
            .store(in: &cancellables)

        refreshHeadphoneStatus()
    }

    func stop() {
        audio.stop()
        power.stop()
        keys.stop()
        bluetooth.stop()
        brightness.stop()
        mediaUsage.stop()
        permissionTimer?.invalidate()
        cancellables.removeAll()
    }

    // MARK: Gösterme

    func show(_ activity: Activity) {
        let kindChanged = current?.kind != activity.kind
        withAnimation(kindChanged ? Design.pop : Design.content) { current = activity }
        if kindChanged, prefs.hapticsEnabled, activity.isTall {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        scheduleDismiss(after: activity.duration)
    }

    /// Başka bir kartı bölmeden gösterir (ör. indirme ilerlemesi).
    func showPassive(_ activity: Activity) {
        guard current == nil || current?.kind == activity.kind else { return }
        show(activity)
    }

    func dismiss() {
        dismissWork?.cancel()
        airDropExpandWork?.cancel()
        withAnimation(Design.close) { current = nil }
    }

    /// Fare kartın üzerindeyken kapanmasın; ayrılınca kısa süre sonra kapansın.
    func setHeld(_ held: Bool) {
        guard held != isHeld else { return }
        isHeld = held
        if held {
            dismissWork?.cancel()
        } else if current != nil {
            scheduleDismiss(after: 1.5)
        }
    }

    private func scheduleDismiss(after delay: Double) {
        dismissWork?.cancel()
        guard !isHeld else { return }
        let work = DispatchWorkItem { [weak self] in self?.dismiss() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static func volumeSymbol(level: Float, muted: Bool) -> String {
        if muted || level <= 0.001 { return "speaker.slash.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        if level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    // MARK: Ses çıkışı ve kulaklık

    /// Cihaz değişiminden sonra kısa bir bekleme: macOS bazen art arda birkaç kez değiştirir.
    private func scheduleOutputCard(for device: OutputDevice?) {
        outputWork?.cancel()
        guard let device, prefs.showOutputActivity || (device.isBluetooth && prefs.showHeadphoneActivity) else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if device.isBluetooth, self.prefs.showHeadphoneActivity {
                self.showHeadphones(device, connected: true)
            } else if self.prefs.showOutputActivity {
                if case .headphones = self.current { return }
                self.show(.audioOutput(name: device.name, symbol: device.symbol))
            }
        }
        outputWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }

    private func showHeadphones(_ device: OutputDevice, connected: Bool) {
        if let bluetoothDevice = HeadphoneBattery.connectedDevice(forAudioDeviceNamed: device.name) {
            showBluetoothDevice(bluetoothDevice, connected: connected, displayName: device.name)
        } else {
            show(.headphones(name: device.name, kind: HeadphoneKind(name: device.name), connected: connected, battery: nil))
        }
    }

    /// Kulaklık kartı. Pil seviyeleri bağlantıdan birkaç saniye sonra gelir; bu yüzden
    /// birkaç kez yeniden okunur ve daha çok bilgi geldikçe kart güncellenir.
    private func showBluetoothDevice(_ device: IOBluetoothDevice, connected: Bool, displayName: String?) {
        let name = displayName ?? device.name ?? L.t("Kulaklık", "Headphones")
        let kind = HeadphoneKind(name: name)
        let address = device.addressString ?? ""
        var shown = prefs.headphoneBattery ? HeadphoneBattery.levels(of: device) : nil
        show(.headphones(name: name, kind: kind, connected: connected, battery: shown))
        guard connected, prefs.headphoneBattery else { return }

        for delay in [0.6, 1.2, 2.0, 3.0, 4.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, case .headphones(let currentName, _, true, _)? = self.current, currentName == name else { return }
                let direct = HeadphoneBattery.levels(of: device)
                HeadphoneBatteryReport.fetch(address: address) { [weak self] report in
                    guard let self else { return }
                    let merged = (direct ?? HeadphoneBatteryLevels()).filling(from: report)
                    guard !merged.isEmpty, merged.knownCount > (shown?.knownCount ?? 0) || merged != shown,
                          case .headphones(let stillName, _, true, _)? = self.current, stillName == name else { return }
                    shown = merged
                    withAnimation(Design.content) {
                        self.current = .headphones(name: name, kind: kind, connected: true, battery: merged)
                    }
                    self.headphoneStatus = HeadphoneStatus(name: name, kind: kind, battery: merged)
                }
            }
        }
    }

    /// Ses çıkışı Bluetooth kulaklıksa adını hemen, pillerini (izin verildiyse) okuyunca gösterir.
    /// Pil bildirmeyen kulaklıklarda yalnızca ad görünür.
    func refreshHeadphoneStatus() {
        guard let device = audio.device, device.isBluetooth else {
            headphoneStatus = nil
            return
        }
        let name = device.name
        let kind = HeadphoneKind(name: name)
        headphoneRefreshedAt = Date()
        let known = headphoneStatus?.name == name ? headphoneStatus?.battery ?? HeadphoneBatteryLevels() : HeadphoneBatteryLevels()
        if headphoneStatus?.name != name { headphoneStatus = HeadphoneStatus(name: name, kind: kind, battery: known) }
        guard prefs.headphoneBattery,
              let bluetoothDevice = HeadphoneBattery.connectedDevice(forAudioDeviceNamed: name) else {
            headphoneStatus = HeadphoneStatus(name: name, kind: kind, battery: HeadphoneBatteryLevels())
            return
        }
        let direct = HeadphoneBattery.levels(of: bluetoothDevice)
        HeadphoneBatteryReport.fetch(address: bluetoothDevice.addressString ?? "") { [weak self] report in
            // Bu arada çıkış değiştiyse eski kulaklığın bilgisini yazma.
            guard let self, self.audio.device?.name == name else { return }
            let merged = (direct ?? HeadphoneBatteryLevels()).filling(from: report)
            self.headphoneStatus = HeadphoneStatus(name: name, kind: kind, battery: merged.isEmpty ? known : merged)
        }
    }

    /// Ada açılırken: pil seviyeleri bir dakikadan eskiyse yeniden okur.
    func refreshHeadphoneStatusIfStale() {
        guard !PreviewRenderer.isRendering else { return }
        if let last = headphoneRefreshedAt, Date().timeIntervalSince(last) < 60 { return }
        refreshHeadphoneStatus()
    }

    // MARK: AirDrop

    /// AirDrop sürerken: "İniyor" ve ilerleme halkası.
    func airDropProgress(name: String, fraction: Double) {
        guard prefs.showAirDropActivity else { return }
        if case .airDrop(let transfer)? = current, transfer.phase != .receiving { return }
        let clamped = fraction.clamped(to: 0...1)
        showPassive(.airDrop(AirDropTransfer(files: [], fraction: clamped, phase: .receiving)))
    }

    /// Dosya(lar) indi: önce tik ve "İndi", sonra kart aynı genişlikte aşağı açılır.
    func airDropFinished(_ urls: [URL]) {
        guard prefs.showAirDropActivity else { return }
        let now = Date()
        recentAirDrops = recentAirDrops.filter { now.timeIntervalSince($0.value) < 30 }
        let fresh = urls.filter { recentAirDrops[$0] == nil }
        guard !fresh.isEmpty else { return }
        fresh.forEach { recentAirDrops[$0] = now }

        var files = fresh
        if case .airDrop(let transfer)? = current {
            files = transfer.files + fresh.filter { !transfer.files.contains($0) }
        }
        let alreadyExpanded: Bool = {
            if case .airDrop(let transfer)? = current { return transfer.phase == .expanded }
            return false
        }()
        if alreadyExpanded {
            withAnimation(Design.content) { current = .airDrop(AirDropTransfer(files: files, fraction: 1, phase: .expanded)) }
            scheduleDismiss(after: 8)
            return
        }

        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            current = .airDrop(AirDropTransfer(files: files, fraction: 1, phase: .done))
        }
        if prefs.hapticsEnabled { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        scheduleDismiss(after: 8)
        airDropExpandWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, case .airDrop(let transfer)? = self.current else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.78)) {
                self.current = .airDrop(AirDropTransfer(files: transfer.files, fraction: 1, phase: .expanded))
            }
            self.scheduleDismiss(after: 8)
        }
        airDropExpandWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75, execute: work)
    }

    // MARK: Sistem göstergesi

    private func setKeyInterception(_ enabled: Bool) {
        permissionTimer?.invalidate()
        permissionTimer = nil
        guard enabled else {
            keys.stop()
            return
        }
        if tryStartKeys() { return }
        // İzin verilene kadar ara ara kontrol et; verilince hemen başla.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] timer in
            let done = MainActor.assumeIsolated { self?.tryStartKeys() ?? true }
            if done { timer.invalidate() }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    private func tryStartKeys() -> Bool {
        keyPermission = MediaKeyInterceptor.hasPermission
        guard keyPermission else {
            // Sistem penceresini yalnızca ilk denemede göster.
            if permissionTimer == nil { keys.start() }
            return false
        }
        return keys.start()
    }

    // MARK: Önizleme

    /// Ekran görüntüleri ve tanıtım videosu için: zamanlayıcı olmadan gösterir.
    func forcePreview(_ activity: Activity?) {
        dismissWork?.cancel()
        current = activity
    }

    func forcePreviewHeadphones(_ status: HeadphoneStatus?) { headphoneStatus = status }

    // MARK: Kendi kendini sınama

    var outputDescription: String { audio.device.map { "\($0.name) [\($0.symbol)]" } ?? "yok" }
    var canSetVolume: Bool { audio.canSetVolume }
    func readBrightnessForSelfTest() -> Float? { brightness.readSynchronously(timeout: 2) }
}
