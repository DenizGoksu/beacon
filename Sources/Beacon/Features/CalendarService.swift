import AppKit
import Combine
@preconcurrency import EventKit
import SwiftUI

/// Toplantı bağlantısı (Zoom, Meet, Teams, FaceTime, Webex).
nonisolated enum MeetingLink {
    private static let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "facetime.apple.com", "webex.com"]

    /// Yalnızca HTTPS ve bilinen toplantı sağlayıcıları; böylece takvim davetindeki
    /// rastgele bir bağlantı "Katıl" düğmesiyle açılmaz.
    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    static func find(in texts: [String?]) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for text in texts.compactMap({ $0 }) {
            let limited = String(text.prefix(5000))
            let range = NSRange(limited.startIndex..., in: limited)
            for match in detector.matches(in: limited, range: range) {
                if let url = match.url, isAllowed(url) { return url }
            }
        }
        return nil
    }
}

nonisolated struct CalendarEvent: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
    let meetingLink: URL?
}

/// Takvimi yalnızca okur: bugünün ve seçilen günün etkinlikleri, ay görünümündeki
/// dolu günler ve toplantıdan önce hatırlatma.
final class CalendarService: ObservableObject {
    enum Access: Equatable { case notDetermined, granted, denied }

    @Published private(set) var access: Access = .notDetermined
    /// Bugünün kalan etkinlikleri (kompakt görünüm ve hatırlatma için).
    @Published private(set) var events: [CalendarEvent] = []
    @Published private(set) var displayedMonth: Date = Calendar.current.startOfMonth(for: Date())
    @Published private(set) var selectedDate = Calendar.current.startOfDay(for: Date())
    /// Gösterilen ayda etkinliği olan günler (1…31).
    @Published private(set) var eventDays: Set<Int> = []
    @Published private(set) var dayEvents: [CalendarEvent] = []

    var onMeetingSoon: ((CalendarEvent) -> Void)?

    private let prefs: Preferences
    private let store = EKEventStore()
    private let fetchQueue = DispatchQueue(label: "dev.denizgoksu.Beacon.calendar", qos: .utility)
    private var remindedIDs: Set<String> = []
    private var timer: Timer?
    private var observer: (any NSObjectProtocol)?
    private var cancellables: Set<AnyCancellable> = []
    private var isPreview = false

    init(prefs: Preferences) {
        self.prefs = prefs
        access = Self.currentAccess()
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    func start() {
        guard timer == nil, !isPreview else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkReminders()
                self?.rollOverIfNeeded()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        prefs.$calendarEnabled
            .sink { [weak self] enabled in if enabled { DispatchQueue.main.async { self?.refresh() } } }
            .store(in: &cancellables)
    }

    /// İzin ilk kez sekme açılınca istenir, uygulama açılır açılmaz değil.
    func requestAccess() {
        guard access == .notDetermined else { return }
        store.requestFullAccessToEvents(completion: offMain { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.access = Self.currentAccess()
                self?.refresh()
            }
        })
    }

    func refresh() {
        guard !isPreview else { return }
        access = Self.currentAccess()
        guard access == .granted, prefs.calendarEnabled, !isPreview else { return }
        // EKEventStore iş parçacığı güvenlidir; okuma arka planda yapılır.
        nonisolated(unsafe) let store = self.store
        let now = Date()
        let calendar = Calendar.current
        let fallback = (title: L.t("Etkinlik", "Event"), color: Design.download)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        fetchQueue.async {
            let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: dayEnd, calendars: nil)
            let today = store.events(matching: predicate)
                .filter { !$0.isAllDay && $0.endDate > now }
                .sorted { $0.startDate < $1.startDate }
                .prefix(20)
                .map { Self.makeEvent($0, fallbackTitle: fallback.title, fallbackColor: fallback.color) }
            DispatchQueue.main.async { [weak self] in
                self?.events = Array(today)
                self?.checkReminders()
            }
        }
        loadMonth()
    }

    func showMonth(offset: Int) {
        guard let month = Calendar.current.date(byAdding: .month, value: offset, to: displayedMonth) else { return }
        displayedMonth = Calendar.current.startOfMonth(for: month)
        loadMonth()
    }

    func select(_ date: Date) {
        selectedDate = Calendar.current.startOfDay(for: date)
        loadMonth()
    }

    private func loadMonth() {
        guard access == .granted, !isPreview else { return }
        // EKEventStore iş parçacığı güvenlidir; okuma arka planda yapılır.
        nonisolated(unsafe) let store = self.store
        let calendar = Calendar.current
        let monthStart = displayedMonth
        let selected = selectedDate
        let fallback = (title: L.t("Etkinlik", "Event"), color: Design.download)
        guard let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart),
              let selectedEnd = calendar.date(byAdding: .day, value: 1, to: selected) else { return }
        fetchQueue.async {
            let monthEvents = store.events(matching: store.predicateForEvents(withStart: monthStart, end: monthEnd, calendars: nil))
            var days = Set<Int>()
            for event in monthEvents {
                var day = max(event.startDate, monthStart)
                let last = min(event.endDate.addingTimeInterval(-1), monthEnd.addingTimeInterval(-1))
                while day <= last {
                    days.insert(calendar.component(.day, from: day))
                    guard let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) else { break }
                    day = next
                }
            }
            let selectedEvents = store.events(matching: store.predicateForEvents(withStart: selected, end: selectedEnd, calendars: nil))
                .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
                .prefix(30)
                .map { Self.makeEvent($0, fallbackTitle: fallback.title, fallbackColor: fallback.color) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.displayedMonth == monthStart, self.selectedDate == selected else { return }
                self.eventDays = days
                self.dayEvents = Array(selectedEvents)
            }
        }
    }

    private func rollOverIfNeeded() {
        let today = Calendar.current.startOfDay(for: Date())
        if selectedDate < today, Calendar.current.isDate(selectedDate, inSameDayAs: today.addingTimeInterval(-1)) {
            select(today)
            refresh()
        }
    }

    /// Toplantıya 5 dakika kala bir kez hatırlatır.
    private func checkReminders() {
        guard prefs.meetingReminder, prefs.calendarEnabled else { return }
        let now = Date()
        for event in events where !remindedIDs.contains(event.id) {
            let lead = event.start.timeIntervalSince(now)
            if lead > 0 && lead <= 5 * 60 + 15 {
                remindedIDs.insert(event.id)
                onMeetingSoon?(event)
                break
            }
        }
    }

    nonisolated private static func makeEvent(_ event: EKEvent, fallbackTitle: String, fallbackColor: Color) -> CalendarEvent {
        let color = event.calendar.flatMap { Color(cgColor: $0.cgColor) } ?? fallbackColor
        let link = MeetingLink.find(in: [event.url?.absoluteString, event.location, event.notes])
        return CalendarEvent(id: (event.eventIdentifier ?? UUID().uuidString) + "\(event.startDate.timeIntervalSince1970)",
                             title: String((event.title ?? fallbackTitle).prefix(120)),
                             start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                             color: color, meetingLink: link)
    }

    func applyPreview(events: [CalendarEvent], eventDays: Set<Int>) {
        isPreview = true
        access = .granted
        self.events = events
        self.eventDays = eventDays
        dayEvents = events
    }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }
}
