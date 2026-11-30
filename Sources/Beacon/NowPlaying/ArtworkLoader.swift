import AppKit

/// Spotify kapak görsellerini indirir ve küçük bir önbellekte tutar.
///
/// Güvenlik: yalnızca HTTPS ve Spotify'ın görsel sunucuları kabul edilir; yönlendirme
/// başka bir alan adına giderse reddedilir. Yanıt en fazla 5 MB olabilir ve görsel
/// küçültülerek açılır.
final class ArtworkLoader {
    private let session: URLSession
    private var cache: [String: NSImage] = [:]
    private var order: [String] = []

    nonisolated private static let allowedHosts = ["i.scdn.co", "mosaic.scdn.co", "image-cdn-ak.spotifycdn.com", "image-cdn-fa.spotifycdn.com"]
    private static let maxBytes = 5_000_000

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.httpCookieStorage = nil
        config.urlCache = nil
        session = URLSession(configuration: config)
    }

    nonisolated static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return allowedHosts.contains(host)
    }

    func image(for url: URL, key: String) async -> NSImage? {
        if let cached = cache[key] { return cached }
        guard Self.isAllowed(url) else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let finalURL = http.url, Self.isAllowed(finalURL),
                  data.count <= Self.maxBytes,
                  let image = ImageTools.thumbnail(data: data, maxPixels: 600) else { return nil }
            store(image, for: key)
            return image
        } catch {
            return nil
        }
    }

    private func store(_ image: NSImage, for key: String) {
        cache[key] = image
        order.append(key)
        if order.count > 20 { cache[order.removeFirst()] = nil }
    }
}
