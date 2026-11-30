import Combine
import Foundation

/// Şu anki hava durumu.
struct WeatherNow: Equatable {
    let city: String
    let temperature: Double
    let code: Int
    let isDay: Bool

    /// WMO hava kodları → SF Symbol.
    var symbol: String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    var summary: String {
        switch code {
        case 0: return L.t("Açık", "Clear")
        case 1, 2: return L.t("Parçalı bulutlu", "Partly cloudy")
        case 3: return L.t("Bulutlu", "Cloudy")
        case 45, 48: return L.t("Sisli", "Foggy")
        case 51...57: return L.t("Çiseliyor", "Drizzle")
        case 61...67, 80...82: return L.t("Yağmurlu", "Rain")
        case 71...77, 85, 86: return L.t("Karlı", "Snow")
        case 95...99: return L.t("Fırtına", "Thunderstorm")
        default: return L.t("Bulutlu", "Cloudy")
        }
    }
}

/// Open-Meteo'dan hava durumu (ücretsiz, anahtarsız).
///
/// Gizlilik: konum izni istenmez; yalnızca kullanıcının yazdığı şehir adı gönderilir.
/// Yalnızca iki sabit alan adına HTTPS ile gidilir; yanıt boyutu sınırlıdır.
final class WeatherService: ObservableObject {
    @Published private(set) var current: WeatherNow?
    @Published private(set) var failed = false

    private let prefs: Preferences
    private let session: URLSession
    private var timer: Timer?
    private var task: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []
    private var resolved: (city: String, name: String, latitude: Double, longitude: Double)?

    private static let allowedHosts: Set<String> = ["geocoding-api.open-meteo.com", "api.open-meteo.com"]

    init(prefs: Preferences) {
        self.prefs = prefs
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.httpCookieStorage = nil
        session = URLSession(configuration: config)
    }

    func start() {
        prefs.$weatherEnabled.combineLatest(prefs.$weatherCity.debounce(for: .seconds(1), scheduler: RunLoop.main),
                                            prefs.$weatherFahrenheit)
            .sink { [weak self] _, _, _ in DispatchQueue.main.async { self?.refresh() } }
            .store(in: &cancellables)
        let timer = Timer(timeInterval: 20 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func refresh() {
        task?.cancel()
        let city = prefs.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard prefs.weatherEnabled, !city.isEmpty else {
            current = nil
            failed = false
            return
        }
        let fahrenheit = prefs.weatherFahrenheit
        let language = prefs.isTurkish ? "tr" : "en"
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let place: (name: String, latitude: Double, longitude: Double)
                if let resolved = self.resolved, resolved.city == city {
                    place = (resolved.name, resolved.latitude, resolved.longitude)
                } else {
                    place = try await self.place(for: city, language: language)
                    self.resolved = (city, place.name, place.latitude, place.longitude)
                }
                let weather = try await self.fetch(place: place, fahrenheit: fahrenheit)
                guard !Task.isCancelled else { return }
                self.current = weather
                self.failed = false
            } catch {
                guard !Task.isCancelled else { return }
                self.failed = true
            }
        }
    }

    private func place(for city: String, language: String) async throws -> (name: String, latitude: Double, longitude: Double) {
        struct Response: Decodable {
            struct Result: Decodable { let name: String; let latitude: Double; let longitude: Double }
            let results: [Result]?
        }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: String(city.prefix(Preferences.maxCityLength))),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: language),
        ]
        let response: Response = try await get(components?.url)
        guard let first = response.results?.first, first.latitude.isFinite, first.longitude.isFinite else {
            throw URLError(.cannotFindHost)
        }
        return (String(first.name.prefix(60)), first.latitude, first.longitude)
    }

    private func fetch(place: (name: String, latitude: Double, longitude: Double), fahrenheit: Bool) async throws -> WeatherNow {
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double
                let weather_code: Int
                let is_day: Int
            }
            let current: Current
        }
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
        ]
        let response: Response = try await get(components?.url)
        return WeatherNow(city: place.name, temperature: response.current.temperature_2m,
                          code: response.current.weather_code, isDay: response.current.is_day == 1)
    }

    private func get<T: Decodable>(_ url: URL?) async throws -> T {
        guard let url, url.scheme == "https", let host = url.host, Self.allowedHosts.contains(host) else {
            throw URLError(.badURL)
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count < 200_000 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func applyPreview(_ weather: WeatherNow?) { current = weather }
}
