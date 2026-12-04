import AppKit
import Combine

/// İndirilenler klasöründeki indirmelerin ilerlemesini izler.
///
/// Tarayıcılar ve AirDrop, indirdikleri dosya için macOS'a bir ilerleme (NSProgress)
/// yayınlar; Finder'daki ilerleme çubukları da bunu kullanır. Beacon bu yayınlara
/// abone olur; dosyaların içeriğini okumaz. Varsayılan olarak İndirilenler izlenir
/// (salt okunur İndirilenler yetkisi); başka bir klasör seçilirse salt okunur yer
/// imiyle hatırlanır.
final class DownloadMonitor: ObservableObject {
    @Published private(set) var folder: URL?

    /// (dosya adı, 0…1)
    var onProgress: ((String, Double) -> Void)?
    var onFinish: ((String) -> Void)?
    var onAirDropProgress: ((String, Double) -> Void)?
    var onAirDropFinish: ((URL) -> Void)?
    /// AirDrop kartı açıkken sıradan "indi" bildirimleri gösterilmesin.
    var isShowingAirDrop: () -> Bool = { false }

    private let defaultsKey = "downloadsFolderBookmark"
    private var subscriber: Any?
    private var observations: [ObjectIdentifier: NSKeyValueObservation] = [:]
    private var lastFraction: [ObjectIdentifier: Double] = [:]
    private var lastReport: [ObjectIdentifier: Date] = [:]
    /// AirDrop olarak tanınan ilerlemeler ve dosyaları.
    private var airDrops: Set<ObjectIdentifier> = []
    private var airDropFiles: [ObjectIdentifier: URL] = [:]

    init() {
        restore()
    }

    // MARK: Klasör

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = L.t("İndirilenler klasörünü seç.", "Choose your Downloads folder.")
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url, saveBookmark: true)
    }

    /// Seçilen klasörü unutur ve varsayılan İndirilenler'e döner.
    func forget() {
        stop()
        if isScoped { folder?.stopAccessingSecurityScopedResource() }
        folder = nil
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        openDefault()
    }

    /// Kullanıcının seçtiği klasör mü (yer imi), yoksa varsayılan İndirilenler mi.
    private(set) var isScoped = false

    /// Kum havuzundaki İndirilenler, kapsayıcıdaki gerçek klasöre giden bir kısayoldur.
    static var defaultFolder: URL? {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.resolvingSymlinksInPath()
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return openDefault() }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else {
            UserDefaults.standard.removeObject(forKey: defaultsKey)
            return openDefault()
        }
        open(url, saveBookmark: stale)
    }

    private func openDefault() {
        guard let url = Self.defaultFolder,
              FileManager.default.isReadableFile(atPath: url.path) else { return }
        stop()
        isScoped = false
        folder = url
        subscribe(to: url)
    }

    private func open(_ url: URL, saveBookmark: Bool) {
        stop()
        if isScoped { folder?.stopAccessingSecurityScopedResource() }
        guard url.startAccessingSecurityScopedResource() else { return openDefault() }
        isScoped = true
        if saveBookmark, let data = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                                          includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
        folder = url
        subscribe(to: url)
    }

    func stop() {
        if let subscriber { Progress.removeSubscriber(subscriber) }
        subscriber = nil
        observations.values.forEach { $0.invalidate() }
        observations.removeAll()
        lastFraction.removeAll()
        lastReport.removeAll()
        airDrops.removeAll()
        airDropFiles.removeAll()
    }

    // MARK: İlerleme

    private func subscribe(to url: URL) {
        subscriber = Progress.addSubscriber(forFileURL: url, withPublishingHandler: offMain { [weak self] progress in
            // Yayın başka bir iş parçacığından gelebilir.
            let box = UncheckedProgress(progress)
            DispatchQueue.main.async { self?.track(box.progress) }
            return offMain {
                DispatchQueue.main.async { self?.untrack(box.progress) }
            }
        })
    }

    private func track(_ progress: Progress) {
        let id = ObjectIdentifier(progress)
        guard observations[id] == nil else { return }
        markIfAirDrop(progress, id: id)
        let box = UncheckedProgress(progress)
        observations[id] = progress.observe(\.fractionCompleted, options: [.new]) { [weak self] _, change in
            let fraction = change.newValue ?? 0
            DispatchQueue.main.async { self?.report(box.progress, id: id, fraction: fraction) }
        }
        report(progress, id: id, fraction: progress.fractionCompleted)
    }

    /// AirDrop'u yürüten sistem servisi ilerlemeyi "alınıyor" türüyle yayınlar;
    /// ayrıca dosyanın karantina etiketi `sharingd` ile başlar.
    private func markIfAirDrop(_ progress: Progress, id: ObjectIdentifier) {
        guard !airDrops.contains(id), Self.isAirDrop(progress) else { return }
        airDrops.insert(id)
        if let url = progress.fileURL { airDropFiles[id] = url }
    }

    private func report(_ progress: Progress, id: ObjectIdentifier, fraction: Double) {
        guard fraction.isFinite else { return }
        markIfAirDrop(progress, id: id)
        let name = Self.name(of: progress)
        if airDrops.contains(id) {
            onAirDropProgress?(name, fraction)
            return
        }
        // Çok sık güncelleme gönderme (saniyede ~4).
        let now = Date()
        if let last = lastReport[id], now.timeIntervalSince(last) < 0.25, fraction < 1 { return }
        lastReport[id] = now
        guard !isShowingAirDrop() else { return }
        if (lastFraction[id] ?? -1) != fraction {
            lastFraction[id] = fraction
            if fraction < 1 { onProgress?(name, fraction) }
        }
    }

    private func untrack(_ progress: Progress) {
        let id = ObjectIdentifier(progress)
        observations[id]?.invalidate()
        observations[id] = nil
        markIfAirDrop(progress, id: id)
        let finished = progress.isFinished || progress.fractionCompleted >= 0.999
        if airDrops.contains(id) {
            if finished, let url = airDropFiles[id] ?? progress.fileURL { onAirDropFinish?(url) }
        } else if finished, !isShowingAirDrop() {
            onFinish?(Self.name(of: progress))
        }
        airDrops.remove(id)
        airDropFiles[id] = nil
        lastFraction[id] = nil
        lastReport[id] = nil
    }

    nonisolated private static func isAirDrop(_ progress: Progress) -> Bool {
        if progress.fileOperationKind == .receiving { return true }
        if let url = progress.fileURL, AirDropMonitor.isRecentAirDrop(url) { return true }
        return false
    }

    private static func name(of progress: Progress) -> String {
        let name = progress.fileURL?.lastPathComponent ?? L.t("Dosya", "File")
        // Tarayıcıların geçici uzantıları (.download, .crdownload, .part) gösterilmez.
        for suffix in [".download", ".crdownload", ".part"] where name.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return String(name.prefix(80))
    }
}

/// NSProgress Sendable değildir; yalnızca ana iş parçacığına taşımak için sarılır.
nonisolated private struct UncheckedProgress: @unchecked Sendable {
    let progress: Progress
    init(_ progress: Progress) { self.progress = progress }
}
