import AppKit
import Combine
import QuickLookThumbnailing

nonisolated struct Screenshot: Identifiable, Equatable {
    var id: URL { url }
    let url: URL
    let date: Date
    var thumbnail: NSImage?
}

/// Ekran görüntüsü klasörünü yalnızca okuyarak son görüntüleri listeler.
///
/// Kum havuzu: kullanıcı klasörü bir kez seçer; erişim güvenli yer imiyle
/// (security-scoped bookmark) hatırlanır. Yalnızca macOS'un "ekran görüntüsü"
/// olarak işaretlediği görseller gösterilir.
final class ScreenshotFolder: ObservableObject {
    @Published private(set) var folder: URL?
    @Published private(set) var screenshots: [Screenshot] = []

    private let defaultsKey = "screenshotFolderBookmark"
    private let queue = DispatchQueue(label: "dev.denizgoksu.Beacon.screenshots", qos: .utility)
    private var watcher: (any DispatchSourceFileSystemObject)?
    private var rescanWork: DispatchWorkItem?
    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff"]
    static let maxItems = 24

    func start() {
        guard folder == nil, let data = UserDefaults.standard.data(forKey: defaultsKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else {
            UserDefaults.standard.removeObject(forKey: defaultsKey)
            return
        }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: defaultsKey)
        }
        folder = url
        watch(url)
    }

    func stop() {
        watcher?.cancel()
        watcher = nil
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = L.t("Ekran görüntülerinin kaydedildiği klasörü seç (genellikle Masaüstü).",
                            "Choose the folder where your screenshots are saved (usually Desktop).")
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                               includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        forget()
        UserDefaults.standard.set(data, forKey: defaultsKey)
        start()
    }

    func forget() {
        stop()
        folder?.stopAccessingSecurityScopedResource()
        folder = nil
        screenshots = []
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    private func watch(_ url: URL) {
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.scheduleRescan() } }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        watcher = source
        rescan()
    }

    private func scheduleRescan() {
        rescanWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.rescan() }
        rescanWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func rescan() {
        guard let folder else { return }
        let extensions = Self.imageExtensions
        let max = Self.maxItems
        queue.async {
            let keys: [URLResourceKey] = [.creationDateKey, .isRegularFileKey]
            let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                     options: [.skipsHiddenFiles])) ?? []
            let shots = urls
                .filter { extensions.contains($0.pathExtension.lowercased()) && Self.isScreenCapture($0) }
                .compactMap { url -> Screenshot? in
                    guard let date = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate else { return nil }
                    return Screenshot(url: url, date: date)
                }
                .sorted { $0.date > $1.date }
                .prefix(max)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let old = Dictionary(uniqueKeysWithValues: self.screenshots.map { ($0.url, $0.thumbnail) })
                self.screenshots = shots.map { var s = $0; s.thumbnail = old[$0.url] ?? nil; return s }
                self.loadThumbnails()
            }
        }
    }

    nonisolated private static func isScreenCapture(_ url: URL) -> Bool {
        let name = "com.apple.metadata:kMDItemIsScreenCapture"
        let size = getxattr(url.path, name, nil, 0, 0, 0)
        return size > 0
    }

    private func loadThumbnails() {
        for shot in screenshots where shot.thumbnail == nil {
            let url = shot.url
            Task { [weak self] in
                let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 240, height: 160),
                                                           scale: 2, representationTypes: .thumbnail)
                guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request),
                      let self, let index = self.screenshots.firstIndex(where: { $0.url == url }) else { return }
                self.screenshots[index].thumbnail = representation.nsImage
            }
        }
    }

    func copy(_ shot: Screenshot) {
        guard let image = NSImage(contentsOf: shot.url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }

    func applyPreview(_ shots: [Screenshot]) { screenshots = shots }
}
