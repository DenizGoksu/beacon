import AppKit

/// "Sorun Bildir…": GitHub'da hata bildirimi formunu Beacon sürümü, macOS sürümü
/// ve Mac modeliyle önceden doldurulmuş açar. Hiçbir veri kendiliğinden gönderilmez;
/// kullanıcı formu görür, düzenler ve isterse gönderir.
enum IssueReporter {
    static let repository = URL(string: "https://github.com/DenizGoksu/beacon")!

    static func open() {
        NSWorkspace.shared.open(reportURL)
    }

    static var reportURL: URL {
        var components = URLComponents(url: repository.appendingPathComponent("issues/new"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "template", value: "bug_report.yml"),
            URLQueryItem(name: "beacon-version", value: appVersion),
            URLQueryItem(name: "macos-version", value: macOSVersion),
            URLQueryItem(name: "mac-model", value: macModel),
        ]
        return components.url ?? repository
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(short) (\($0))" } ?? short
    }

    static var macOSVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    /// Örn. "Mac15,6" ve "Apple Silicon"/"Intel". Seri numarası ya da kişisel bilgi içermez.
    static var macModel: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        let model = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        #if arch(arm64)
        let chip = "Apple Silicon"
        #else
        let chip = "Intel"
        #endif
        return model.isEmpty ? chip : "\(model), \(chip)"
    }
}
