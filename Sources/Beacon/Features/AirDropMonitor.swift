import Foundation

/// İndirilenler klasörüne AirDrop ile gelen dosyaları fark eder.
///
/// macOS, AirDrop ile alınan her dosyaya karantina etiketi koyar; etiketi koyan
/// uygulama `sharingd`'dir (AirDrop'u yürüten sistem servisi). Beacon klasörde yeni
/// beliren dosyaların yalnızca bu etiketine ve boyutuna bakar; içerikleri okunmaz.
/// Klasöre erişim, indirme ilerlemesi için seçilen klasörün yer iminden gelir.
final class AirDropMonitor {
    /// Kısa aralıklarla gelen dosyalar tek kartta toplanır.
    var onReceive: (([URL]) -> Void)?

    private var folder: URL?
    private var source: (any DispatchSourceFileSystemObject)?
    private var known: Set<String> = []
    private var scanWork: DispatchWorkItem?
    private var batch: [URL] = []
    private var flushWork: DispatchWorkItem?

    /// Karantina etiketi bundan eskiyse dosya şimdi gelmemiştir (ör. başka
    /// klasörden taşınmış eski bir AirDrop dosyası).
    nonisolated private static let maxAge: TimeInterval = 10 * 60

    func watch(_ folder: URL?) {
        stop()
        guard let folder else { return }
        self.folder = folder
        known = Self.names(in: folder)
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in self?.scheduleScan() }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
        scanWork?.cancel()
        flushWork?.cancel()
        batch.removeAll()
        folder = nil
    }

    private func scheduleScan() {
        scanWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.scan() }
        scanWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func scan() {
        guard let folder else { return }
        let current = Self.names(in: folder)
        let added = current.subtracting(known)
        known = current
        for name in added where !name.hasPrefix(".") {
            check(folder.appendingPathComponent(name), attempt: 0, lastSize: -1)
        }
    }

    /// Aktarım sürerken dosya büyür; boyutu bir saniye boyunca değişmeyince gelmiş sayılır.
    private func check(_ url: URL, attempt: Int, lastSize: Int64) {
        // URL karşılaştırması sondaki "/" yüzünden aynı klasörü farklı sayabilir; yollar karşılaştırılır.
        guard let folder, url.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path,
              Self.isRecentAirDrop(url) else { return }
        let size = Self.size(of: url)
        if size >= 0 && size == lastSize {
            enqueue(url)
            return
        }
        guard attempt < 120 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.check(url, attempt: attempt + 1, lastSize: size)
        }
    }

    private func enqueue(_ url: URL) {
        batch.append(url)
        flushWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.batch.isEmpty else { return }
            let files = self.batch
            self.batch.removeAll()
            self.onReceive?(files)
        }
        flushWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    // MARK: - Dosya bilgileri

    private static func names(in folder: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
    }

    /// Karantina etiketi "bayraklar;zaman;uygulama;kimlik" biçimindedir; zaman onaltılık saniyedir.
    nonisolated static func isRecentAirDrop(_ url: URL, now: Date = Date()) -> Bool {
        guard let value = xattr("com.apple.quarantine", of: url) else { return false }
        return isRecentAirDrop(quarantine: value, now: now)
    }

    /// Yaşına bakmadan: dosya AirDrop ile mi gelmiş (yalnızca kendi kendini sınama için).
    nonisolated static func hasAirDropTag(_ url: URL) -> Bool {
        guard let value = xattr("com.apple.quarantine", of: url) else { return false }
        let fields = value.split(separator: ";", omittingEmptySubsequences: false)
        return fields.count >= 3 && fields[2].lowercased() == "sharingd"
    }

    nonisolated static func isRecentAirDrop(quarantine value: String, now: Date = Date()) -> Bool {
        let fields = value.split(separator: ";", omittingEmptySubsequences: false)
        guard fields.count >= 3, fields[2].lowercased() == "sharingd",
              let seconds = UInt64(fields[1], radix: 16) else { return false }
        let age = now.timeIntervalSince(Date(timeIntervalSince1970: TimeInterval(seconds)))
        return age > -60 && age < maxAge
    }

    nonisolated private static func xattr(_ name: String, of url: URL) -> String? {
        url.withUnsafeFileSystemRepresentation { path -> String? in
            guard let path else { return nil }
            let length = getxattr(path, name, nil, 0, 0, 0)
            guard length > 0, length < 4096 else { return nil }
            var buffer = [UInt8](repeating: 0, count: length)
            guard getxattr(path, name, &buffer, length, 0, 0) == length else { return nil }
            return String(decoding: buffer, as: UTF8.self)
        }
    }

    /// Klasörler (AirDrop ile klasör de gönderilebilir) için 0 döner; ilk kontrolde sabit sayılır.
    private static func size(of url: URL) -> Int64 {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey]) else { return -1 }
        if values.isDirectory == true { return 0 }
        return Int64(values.fileSize ?? -1)
    }
}
