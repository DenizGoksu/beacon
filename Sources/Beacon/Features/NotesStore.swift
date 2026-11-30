import Combine
import Foundation

/// Adadaki hızlı not. Uygulama kapansa da kalır (Application Support içinde, yalnızca bu Mac'te).
final class NotesStore: ObservableObject {
    @Published var text: String {
        didSet {
            if text.count > Self.maxLength { text = String(text.prefix(Self.maxLength)) }
            scheduleSave()
        }
    }

    static let maxLength = 20_000
    private let url: URL?
    private var saveWork: DispatchWorkItem?
    private var isPreview = false

    init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Beacon", isDirectory: true)
        url = folder?.appendingPathComponent("notes.txt")
        if let folder { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        text = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    private func scheduleSave() {
        guard !isPreview else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.save() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func save() {
        guard let url, !isPreview else { return }
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    func applyPreview(_ value: String) {
        isPreview = true
        text = value
    }
}
