import CoreAudio
import CoreMediaIO
import Foundation

/// Mikrofon ya da kamera başka bir uygulama tarafından açılınca haber verir.
///
/// Yalnızca cihazın "bir yerde çalışıyor" bayrağına bakılır; ses ya da görüntü
/// hiçbir zaman alınmaz.
final class MediaUsageMonitor {
    enum Kind: Sendable { case microphone, camera }

    var onStart: ((Kind) -> Void)?
    /// Beacon'ın kendi kamera aynası açıkken uyarı çıkmasın.
    var ignoreCamera: () -> Bool = { false }

    private var timer: Timer?
    private var micOn = false
    private var cameraOn = false

    func start() {
        guard timer == nil else { return }
        micOn = Self.microphoneInUse()
        cameraOn = Self.cameraInUse()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        let mic = Self.microphoneInUse()
        let camera = Self.cameraInUse()
        if mic, !micOn { onStart?(.microphone) }
        if camera, !cameraOn, !ignoreCamera() { onStart?(.camera) }
        micOn = mic
        cameraOn = camera
    }

    static func microphoneInUse() -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown else { return false }
        address.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        var running: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }

    static func cameraInUse() -> Bool {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size) == noErr, size > 0 else { return false }
        let count = Int(size) / MemoryLayout<CMIOObjectID>.size
        var devices = [CMIOObjectID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &used, &devices) == noErr else { return false }
        address.mSelector = CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
        for device in devices {
            var running: UInt32 = 0
            let runningSize = UInt32(MemoryLayout<UInt32>.size)
            if CMIOObjectGetPropertyData(device, &address, 0, nil, runningSize, &used, &running) == noErr, running != 0 {
                return true
            }
        }
        return false
    }
}
