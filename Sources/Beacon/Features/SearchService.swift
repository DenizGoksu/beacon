import AppKit

/// Arama sekmesindeki bir sonuç.
struct SearchResult: Identifiable, Equatable {
    enum Kind: Equatable {
        case app(URL)
        /// Hesap makinesi sonucu; seçilince panoya kopyalanır.
        case calculation(String)
        case command(SearchCommand)
        case web(String)
    }

    let id: String
    let title: String
    let subtitle: String
    let kind: Kind

    var symbol: String {
        switch kind {
        case .app: return "app"
        case .calculation: return "equal.circle.fill"
        case .command(let command): return command.symbol
        case .web: return "globe"
        }
    }
}

/// Beacon'ın kendi eylemleri; aramada adıyla bulunur.
enum SearchCommand: Equatable {
    case openTab(IslandTab)
    case startTimer
    case settings

    var symbol: String {
        switch self {
        case .openTab(let tab): return tab.symbol
        case .startTimer: return "play.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Spotlight'a benzer hızlı arama: uygulamalar, hesap makinesi, Beacon komutları ve web.
///
/// Kum havuzu nedeniyle dosya içerikleri aranmaz; yalnızca uygulama klasörlerinin
/// adları listelenir (bu klasörler her uygulamaya okunabilir). Yazılan metin hiçbir
/// yere gönderilmez; yalnızca kullanıcı "Web'de ara"yı seçerse tarayıcıda açılır.
final class SearchService: ObservableObject {
    @Published var query = "" { didSet { if query != oldValue { refresh() } } }
    @Published private(set) var results: [SearchResult] = []
    @Published var selection = 0

    static let maxResults = 4

    nonisolated struct App {
        let url: URL
        let name: String
        let key: String
        let words: [String]
        let initials: String
    }

    private var apps: [App] = []
    private var indexedAt = Date.distantPast
    private var isIndexing = false
    private var iconCache: [URL: NSImage] = [:]
    private let queue = DispatchQueue(label: "dev.denizgoksu.Beacon.search", qos: .userInitiated)

    /// Sekme açılınca çağrılır; dizin beş dakikadan eskiyse arka planda yenilenir.
    func prepare() {
        guard !isIndexing, Date().timeIntervalSince(indexedAt) > 300 else { return }
        isIndexing = true
        queue.async { [weak self] in
            let apps = Self.scanApplications()
            DispatchQueue.main.async {
                guard let self else { return }
                self.apps = apps
                self.indexedAt = Date()
                self.isIndexing = false
                self.refresh()
            }
        }
    }

    func reset() {
        query = ""
        selection = 0
    }

    func moveSelection(_ offset: Int) {
        guard !results.isEmpty else { return }
        selection = min(max(selection + offset, 0), results.count - 1)
    }

    var selectedResult: SearchResult? {
        results.indices.contains(selection) ? results[selection] : nil
    }

    func icon(for url: URL) -> NSImage? {
        if let cached = iconCache[url] { return cached }
        let icon = ImageTools.rasterize(NSWorkspace.shared.icon(forFile: url.path), side: 40)
        iconCache[url] = icon
        return icon
    }

    // MARK: - Sonuçlar

    private func refresh() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        selection = 0
        guard !text.isEmpty else { results = []; return }
        let key = Self.normalize(text)
        var list: [SearchResult] = []

        if let value = Calculator.evaluate(text) {
            let formatted = Calculator.format(value)
            list.append(SearchResult(id: "calc", title: "= \(formatted)", subtitle: L.t("Kopyalamak için ↩", "↩ to copy"),
                                     kind: .calculation(formatted)))
        }

        let scoredApps = apps.compactMap { app -> (App, Int)? in
            Self.score(app, key: key).map { (app, $0) }
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.name.count < $1.0.name.count }
        for (app, _) in scoredApps.prefix(Self.maxResults) {
            list.append(SearchResult(id: app.url.path, title: app.name, subtitle: L.t("Uygulama", "Application"), kind: .app(app.url)))
        }

        for (command, title) in Self.commands() where Self.normalize(title).hasPrefix(key) || (key.count >= 3 && Self.normalize(title).contains(key)) {
            list.append(SearchResult(id: "cmd-\(title)", title: title, subtitle: "Beacon", kind: .command(command)))
        }

        list = Array(list.prefix(Self.maxResults - 1))
        list.append(SearchResult(id: "web", title: L.t("“\(text)” için web'de ara", "Search the web for “\(text)”"),
                                 subtitle: "Google", kind: .web(text)))
        results = list
    }

    private static func commands() -> [(SearchCommand, String)] {
        var list: [(SearchCommand, String)] = [
            (.settings, L.t("Beacon Ayarları", "Beacon Settings")),
            (.startTimer, L.t("Zamanlayıcıyı başlat", "Start timer")),
        ]
        for tab in IslandTab.allCases where tab != .search && tab.isEnabled(in: .shared) {
            list.append((.openTab(tab), tab.title))
        }
        return list
    }

    /// Tam eşleşme > baştan eşleşme > kelime başı > baş harfler > içinde geçme.
    private static func score(_ app: App, key: String) -> Int? {
        if app.key == key { return 100 }
        if app.key.hasPrefix(key) { return 80 }
        if app.words.contains(where: { $0.hasPrefix(key) }) { return 60 }
        if key.count >= 2, app.initials.hasPrefix(key) { return 50 }
        if key.count >= 2, app.key.contains(key) { return 30 }
        return nil
    }

    /// Büyük/küçük harf ve aksan duyarsız; Türkçe "ı/İ" da "i" sayılır.
    nonisolated static func normalize(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
    }

    // MARK: - Uygulama dizini

    /// Testler için `internal`.
    nonisolated static func scanApplications() -> [App] {
        var folders = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                       "/System/Library/CoreServices/Applications"]
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            folders.append(String(cString: dir) + "/Applications")
        }
        let fm = FileManager.default
        var seen = Set<String>()
        var apps: [App] = []

        func add(_ url: URL) {
            let name = fm.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            guard seen.insert(name).inserted else { return }
            let key = normalize(name)
            let words = key.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            apps.append(App(url: url, name: TextSanitizer.clean(name, limit: 80), key: key, words: words,
                            initials: String(words.compactMap(\.first))))
        }

        // `.skipsHiddenFiles` kullanılmaz: macOS, /Applications/Safari.app gibi
        // sistem uygulamalarına giden bağlantıları "gizli" olarak işaretler.
        func list(_ url: URL) -> [URL] {
            ((try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey])) ?? [])
                .filter { !$0.lastPathComponent.hasPrefix(".") }
        }

        for folder in folders {
            for entry in list(URL(fileURLWithPath: folder)) {
                if entry.pathExtension == "app" {
                    add(entry)
                } else if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    // "Adobe Photoshop/Photoshop.app" gibi bir alt klasör.
                    list(entry).filter { $0.pathExtension == "app" }.forEach(add)
                }
            }
        }
        return apps
    }

    // MARK: - Önizleme

    func applyPreview(query: String, apps names: [String]) {
        apps = names.map { name in
            let key = Self.normalize(name)
            let words = key.split(separator: " ").map(String.init)
            return App(url: URL(fileURLWithPath: "/System/Applications/\(name).app"), name: name, key: key, words: words,
                       initials: String(words.compactMap(\.first)))
        }
        indexedAt = Date()
        self.query = query
    }
}

/// Dört işlem, üs, yüzde ve parantez destekleyen küçük hesap makinesi.
/// `NSExpression` yerine elle yazılmış ayrıştırıcı: hatalı girdide çökmez,
/// fonksiyon çağrısı gibi beklenmedik bir şey çalıştırmaz.
enum Calculator {
    /// Yalnızca içinde en az bir işlem olan ifadeler hesaplanır ("2026" bir arama terimidir).
    static func evaluate(_ text: String) -> Double? {
        let source = text.replacingOccurrences(of: " ", with: "")
        guard source.count <= 120, source.contains(where: \.isNumber),
              source.contains(where: { "+-*/×÷^%x()".contains($0) }) else { return nil }
        var parser = Parser(Array(source))
        guard let value = parser.expression(), parser.isAtEnd, value.isFinite, abs(value) < 1e15 else { return nil }
        return value
    }

    static func format(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Preferences.shared.locale
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 8
        formatter.usesGroupingSeparator = abs(value) >= 10_000
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private struct Parser {
        let chars: [Character]
        var index = 0
        var depth = 0

        init(_ chars: [Character]) { self.chars = chars }

        var isAtEnd: Bool { index >= chars.count }
        private var peek: Character? { index < chars.count ? chars[index] : nil }

        mutating func expression() -> Double? {
            guard var value = term() else { return nil }
            while let op = peek, op == "+" || op == "-" {
                index += 1
                guard let rhs = term() else { return nil }
                value = op == "+" ? value + rhs : value - rhs
            }
            return value
        }

        mutating func term() -> Double? {
            guard var value = power() else { return nil }
            while let op = peek, "*×x/÷".contains(op) {
                index += 1
                guard let rhs = power() else { return nil }
                if "/÷".contains(op) {
                    guard rhs != 0 else { return nil }
                    value /= rhs
                } else {
                    value *= rhs
                }
            }
            return value
        }

        mutating func power() -> Double? {
            guard let base = unary() else { return nil }
            if peek == "^" {
                index += 1
                guard let exponent = power() else { return nil }
                return pow(base, exponent)
            }
            return base
        }

        mutating func unary() -> Double? {
            if peek == "-" { index += 1; return unary().map { -$0 } }
            if peek == "+" { index += 1; return unary() }
            guard var value = primary() else { return nil }
            while peek == "%" { index += 1; value /= 100 }
            return value
        }

        mutating func primary() -> Double? {
            if peek == "(" {
                depth += 1
                guard depth < 32 else { return nil }
                index += 1
                let value = expression()
                guard peek == ")" else { return nil }
                index += 1
                depth -= 1
                return value
            }
            // Ondalık ayırıcı olarak hem nokta hem virgül (Türkçe) kabul edilir.
            var digits = ""
            while let c = peek, c.isASCII, c.isNumber || c == "." || c == "," {
                digits.append(c == "," ? "." : c)
                index += 1
            }
            return Double(digits)
        }
    }
}
