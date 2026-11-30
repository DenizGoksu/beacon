import AppKit
import SwiftUI

/// Başka bir uygulamanın ya da betiğin `beacon://` ile başlattığı canlı etkinlik
/// (iPhone'daki Live Activities gibi): derleme, yükleme, yemek siparişi…
struct LiveActivity: Equatable, Identifiable {
    let id: String
    var title: String
    var subtitle: String
    var symbol: String
    var tint: LiveTint
    /// 0…1; nil ise belirsiz ilerleme.
    var progress: Double?
    var finished = false
    var updated = Date()
    /// Bu süre boyunca güncellenmezse kendiliğinden kaldırılır.
    var ttl: TimeInterval
}

enum LiveTint: String, CaseIterable {
    case blue, green, orange, red, purple, pink, yellow, teal, gray

    var color: Color {
        switch self {
        case .blue: return Design.download
        case .green: return Design.charging
        case .orange: return .orange
        case .red: return Design.warning
        case .purple: return .purple
        case .pink: return .pink
        case .yellow: return Design.sun
        case .teal: return Design.rest
        case .gray: return Color(white: 0.7)
        }
    }
}

/// `beacon://activity` adreslerini işler ve süren etkinlikleri tutar.
///
/// Biçim (tüm parametreler isteğe bağlı, `id` hariç):
///
///     beacon://activity?id=derleme&title=Derleniyor&subtitle=Beacon&symbol=hammer.fill&tint=blue&progress=0.4
///     beacon://activity/end?id=derleme&subtitle=Bitti
///
/// Güvenlik: adresi Mac'teki her uygulama açabilir (tarayıcılar önce kullanıcıya
/// sorar). Bu yüzden etkinlikler yalnızca metin ve simge gösterir; buton,
/// bağlantı ya da dosya açma gibi bir eylem içermez. Metinler temizlenip
/// kısaltılır, aynı anda en fazla birkaç etkinlik ve saniyede sınırlı sayıda
/// güncelleme kabul edilir. Özellik ayarlardan kapatılabilir.
final class LiveActivityStore: ObservableObject {
    enum Change { case started, updated, ended }

    @Published private(set) var activities: [LiveActivity] = []
    var onChange: ((LiveActivity, Change) -> Void)?

    static let maxCount = 4
    static let defaultTTL: TimeInterval = 15 * 60
    private var recentEvents: [Date] = []
    private var sweepTimer: Timer?

    /// Kompakt adada gösterilen: en son güncellenen, bitmemiş etkinlik.
    var current: LiveActivity? {
        activities.filter { !$0.finished }.max { $0.updated < $1.updated }
    }

    /// İşlenen bir adresse true (yanlış biçimli ya da sınırı aşan adresler yok sayılır).
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "beacon", url.host?.lowercased() == "activity",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        var query: [String: String] = [:]
        // Aynı parametre birden çok kez verilirse ilki geçerlidir.
        for item in (components.queryItems ?? []).prefix(20) where query[item.name.lowercased()] == nil {
            query[item.name.lowercased()] = item.value ?? ""
        }
        guard let id = Self.cleanID(query["id"]), allowEvent() else { return false }

        switch url.path.lowercased() {
        case "/end", "/stop":
            end(id: id, query: query)
        case "", "/", "/start", "/update":
            upsert(id: id, query: query)
        default:
            return false
        }
        return true
    }

    func endAll() {
        activities.removeAll()
        stopSweepIfIdle()
    }

    // MARK: - Ekleme ve güncelleme

    private func upsert(id: String, query: [String: String]) {
        if let index = activities.firstIndex(where: { $0.id == id }) {
            var activity = activities[index]
            apply(query, to: &activity)
            activity.finished = false
            activity.updated = Date()
            activities[index] = activity
            onChange?(activity, query["alert"] == "1" ? .started : .updated)
        } else {
            var activity = LiveActivity(id: id, title: id, subtitle: "", symbol: "sparkles", tint: .blue,
                                        progress: nil, ttl: Self.defaultTTL)
            apply(query, to: &activity)
            if activities.count >= Self.maxCount, let oldest = activities.min(by: { $0.updated < $1.updated }) {
                activities.removeAll { $0.id == oldest.id }
            }
            activities.append(activity)
            onChange?(activity, .started)
        }
        startSweep()
    }

    private func end(id: String, query: [String: String]) {
        guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
        var activity = activities[index]
        apply(query, to: &activity)
        activity.finished = true
        if query["progress"] == nil, activity.progress != nil { activity.progress = 1 }
        activities.remove(at: index)
        onChange?(activity, .ended)
        stopSweepIfIdle()
    }

    private func apply(_ query: [String: String], to activity: inout LiveActivity) {
        if let title = query["title"].map({ TextSanitizer.clean($0, limit: 60) }), !title.isEmpty { activity.title = title }
        if let subtitle = query["subtitle"] { activity.subtitle = TextSanitizer.clean(subtitle, limit: 80) }
        if let symbol = Self.cleanSymbol(query["symbol"]) { activity.symbol = symbol }
        if let tint = query["tint"].flatMap({ LiveTint(rawValue: $0.lowercased()) }) { activity.tint = tint }
        if let raw = query["progress"] {
            if let value = Double(raw.replacingOccurrences(of: ",", with: ".")), value.isFinite {
                // 0…1 ya da 0…100 kabul edilir.
                activity.progress = min(max(value > 1 ? value / 100 : value, 0), 1)
            } else {
                activity.progress = nil
            }
        }
        if let ttl = query["ttl"].flatMap(Double.init), ttl.isFinite {
            activity.ttl = min(max(ttl, 10), 24 * 60 * 60)
        }
    }

    // MARK: - Doğrulama

    /// Kimlik: en fazla 40 karakter, yalnızca harf, rakam, nokta, tire, alt çizgi.
    static func cleanID(_ value: String?) -> String? {
        guard let value, !value.isEmpty, value.count <= 40 else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        guard value.unicodeScalars.allSatisfy({ allowed.contains($0) && $0.isASCII }) else { return nil }
        return value
    }

    /// Yalnızca sistemde gerçekten bulunan SF Symbols adları kabul edilir.
    static func cleanSymbol(_ value: String?) -> String? {
        guard let value, !value.isEmpty, value.count <= 60,
              value.unicodeScalars.allSatisfy({ $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == ".") }),
              NSImage(systemSymbolName: value, accessibilityDescription: nil) != nil else { return nil }
        return value
    }

    /// Saniyede en fazla 20 olay; fazlası sessizce atılır.
    private func allowEvent(now: Date = Date()) -> Bool {
        recentEvents.removeAll { now.timeIntervalSince($0) > 1 }
        guard recentEvents.count < 20 else { return false }
        recentEvents.append(now)
        return true
    }

    // MARK: - Eskiyenleri temizleme

    private func startSweep() {
        guard sweepTimer == nil else { return }
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in self?.sweep() }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        sweepTimer = timer
    }

    private func sweep(now: Date = Date()) {
        activities.removeAll { now.timeIntervalSince($0.updated) > $0.ttl }
        stopSweepIfIdle()
    }

    private func stopSweepIfIdle() {
        guard activities.isEmpty else { return }
        sweepTimer?.invalidate()
        sweepTimer = nil
    }

    // MARK: - Önizleme

    func applyPreview(_ activity: LiveActivity) {
        activities = [activity]
    }
}
