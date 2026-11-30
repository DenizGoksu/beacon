import AppKit
import Combine

/// Rafta bekleyen dosya. Dosyanın kendisi taşınmaz; yalnızca yeri tutulur.
struct ShelfItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let name: String
    let icon: NSImage
}

/// Adaya sürüklenen dosyaların geçici rafı. Beacon kapanınca boşalır.
final class ShelfStore: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []
    static let maxItems = 40

    func add(_ urls: [URL]) {
        let existing = Set(items.map(\.url))
        let new = urls.filter { $0.isFileURL && !existing.contains($0) }.map { url in
            ShelfItem(url: url, name: url.lastPathComponent, icon: NSWorkspace.shared.icon(forFile: url.path))
        }
        items.append(contentsOf: new)
        if items.count > Self.maxItems { items.removeFirst(items.count - Self.maxItems) }
    }

    func remove(_ item: ShelfItem) { items.removeAll { $0.id == item.id } }
    func clear() { items.removeAll() }

    var canAirDrop: Bool { NSSharingService(named: .sendViaAirDrop)?.canPerform(withItems: items.map(\.url)) ?? false }

    /// Seçili (ya da tüm) dosyaları AirDrop ile gönder.
    func airDrop(_ selection: [ShelfItem]? = nil) {
        let urls = (selection ?? items).map(\.url)
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else { return }
        service.perform(withItems: urls)
    }
}
