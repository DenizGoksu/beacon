import AppKit

/// Hedef/eylem yerine kapanış (closure) çalıştıran menü öğesi.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, symbol: String? = nil, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }

    @available(*, unavailable)
    nonisolated override init(title: String, action: Selector?, keyEquivalent: String) { fatalError("kullanılmaz") }

    @available(*, unavailable)
    nonisolated required init(coder: NSCoder) { fatalError("init(coder:) kullanılmaz") }

    @objc private func run() { handler() }
}
