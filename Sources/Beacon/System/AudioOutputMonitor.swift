import AudioToolbox
import CoreAudio
import Foundation

/// Varsayılan ses çıkışı cihazı.
struct OutputDevice: Equatable, Sendable {
    let id: AudioDeviceID
    let name: String
    let isBluetooth: Bool
    let transport: UInt32

    /// Cihaz türüne uygun SF Symbol.
    var symbol: String {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "tv"
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        case kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt: return "hifispeaker.fill"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return HeadphoneKind(name: name).symbol
        default: return "speaker.wave.2.fill"
        }
    }
}

/// Ses seviyesini ve çıkış cihazını CoreAudio dinleyicileriyle izler.
final class AudioOutputMonitor {
    /// (seviye 0…1, sessiz mi)
    var onVolumeChange: ((Float, Bool) -> Void)?
    var onDeviceChange: ((OutputDevice?) -> Void)?

    private(set) var device: OutputDevice?
    private(set) var volume: Float = 0
    private(set) var muted = false
    /// Cihaz değişince ilk seviye bildirimi "ses değişti" sayılmasın.
    private var ignoreVolumeUntil = Date.distantPast
    private let queue = DispatchQueue.main
    private var defaultDeviceListener: AudioObjectPropertyListenerBlock?
    private var deviceListener: AudioObjectPropertyListenerBlock?

    private static var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    private static var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private static var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)

    func start() {
        guard defaultDeviceListener == nil else { return }
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.defaultDeviceChanged() }
        }
        defaultDeviceListener = listener
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.defaultDeviceAddress, queue, listener)
        attach(to: Self.currentDevice())
    }

    func stop() {
        detach()
        if let listener = defaultDeviceListener {
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.defaultDeviceAddress, queue, listener)
        }
        defaultDeviceListener = nil
    }

    /// Ses seviyesi değiştirilebilir mi (bazı HDMI cihazlarında değiştirilemez).
    var canSetVolume: Bool {
        guard let device else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device.id, &Self.volumeAddress, &settable) == noErr && settable.boolValue
    }

    /// Ses tuşları için: 1/16 adım; ⌥⇧ ile 1/64.
    func step(up: Bool, fine: Bool) {
        guard let device, canSetVolume else { return }
        let increment: Float = fine ? 1 / 64 : 1 / 16
        var target = (volume + (up ? increment : -increment)).clamped(to: 0...1)
        // Adımlara oturt; böylece 16 basışta tam dolar.
        target = (target / increment).rounded() * increment
        if muted && up { setMuted(false) }
        var value = target
        AudioObjectSetPropertyData(device.id, &Self.volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        if target == 0 && !up { setMuted(true) }
    }

    func toggleMute() { setMuted(!muted) }

    // MARK: -

    private func defaultDeviceChanged() {
        let new = Self.currentDevice()
        guard new != device else { return }
        attach(to: new)
        onDeviceChange?(new)
    }

    private func attach(to newDevice: OutputDevice?) {
        detach()
        device = newDevice
        ignoreVolumeUntil = Date().addingTimeInterval(0.6)
        guard let newDevice else { return }
        let (level, isMuted) = Self.readVolume(newDevice.id)
        volume = level ?? 0
        muted = isMuted
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.volumeChanged() }
        }
        deviceListener = listener
        AudioObjectAddPropertyListenerBlock(newDevice.id, &Self.volumeAddress, queue, listener)
        AudioObjectAddPropertyListenerBlock(newDevice.id, &Self.muteAddress, queue, listener)
    }

    private func detach() {
        if let device, let listener = deviceListener {
            AudioObjectRemovePropertyListenerBlock(device.id, &Self.volumeAddress, queue, listener)
            AudioObjectRemovePropertyListenerBlock(device.id, &Self.muteAddress, queue, listener)
        }
        deviceListener = nil
    }

    private func volumeChanged() {
        guard let device else { return }
        let (level, isMuted) = Self.readVolume(device.id)
        guard let level else { return }
        let changed = abs(level - volume) > 0.001 || isMuted != muted
        volume = level
        muted = isMuted
        if changed, Date() >= ignoreVolumeUntil { onVolumeChange?(level, isMuted) }
    }

    private func setMuted(_ value: Bool) {
        guard let device else { return }
        var flag: UInt32 = value ? 1 : 0
        AudioObjectSetPropertyData(device.id, &Self.muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &flag)
    }

    private static func readVolume(_ id: AudioDeviceID) -> (Float?, Bool) {
        var level: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        let volumeOK = AudioObjectGetPropertyData(id, &volumeAddress, 0, nil, &size, &level) == noErr
        var mute: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        let muteOK = AudioObjectGetPropertyData(id, &muteAddress, 0, nil, &size, &mute) == noErr
        return (volumeOK ? level : nil, muteOK && mute != 0)
    }

    private static func currentDevice() -> OutputDevice? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }

        var nameAddress = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName,
                                                     mScope: kAudioObjectPropertyScopeGlobal,
                                                     mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let nameOK = AudioObjectGetPropertyData(id, &nameAddress, 0, nil, &size, &name) == noErr
        let deviceName = nameOK ? (name?.takeRetainedValue() as String? ?? "") : ""

        var transportAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType,
                                                          mScope: kAudioObjectPropertyScopeGlobal,
                                                          mElement: kAudioObjectPropertyElementMain)
        var transport: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(id, &transportAddress, 0, nil, &size, &transport)
        let bluetooth = transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
        return OutputDevice(id: id, name: deviceName, isBluetooth: bluetooth, transport: transport)
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
