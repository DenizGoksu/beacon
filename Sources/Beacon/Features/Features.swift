import Foundation

/// Açık adadaki sekmeler.
enum IslandTab: String, CaseIterable, Identifiable {
    case search, assistant, music, calendar, timer, notes, shelf, history, mirror
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .search: return "magnifyingglass"
        case .assistant: return "sparkle"
        case .music: return "music.note"
        case .calendar: return "calendar"
        case .timer: return "timer"
        case .notes: return "note.text"
        case .shelf: return "tray.full"
        case .history: return "clock.arrow.circlepath"
        case .mirror: return "person.crop.square"
        }
    }

    var title: String {
        switch self {
        case .search: return L.t("Ara", "Search")
        case .assistant: return Preferences.shared.aiProvider.title
        case .music: return L.t("Müzik", "Music")
        case .calendar: return L.t("Takvim", "Calendar")
        case .timer: return L.t("Zamanlayıcı", "Timer")
        case .notes: return L.t("Notlar", "Notes")
        case .shelf: return L.t("Raf", "Shelf")
        case .history: return L.t("Pano", "Clipboard")
        case .mirror: return L.t("Ayna", "Mirror")
        }
    }

    func isEnabled(in prefs: Preferences) -> Bool {
        switch self {
        case .search: return prefs.searchEnabled
        case .assistant: return prefs.assistantEnabled
        case .music: return true
        case .calendar: return prefs.calendarEnabled
        case .timer: return prefs.pomodoroEnabled
        case .notes: return prefs.notesEnabled
        case .shelf: return prefs.shelfEnabled
        case .history: return prefs.historyEnabled
        case .mirror: return prefs.mirrorEnabled
        }
    }
}

/// Sekmelerin arkasındaki servisler; uygulama boyunca tek örnek.
final class Features {
    let calendar: CalendarService
    let pomodoro: PomodoroTimer
    let shelf = ShelfStore()
    let mirror = CameraMirror()
    let clipboard: ClipboardHistory
    let screenshots = ScreenshotFolder()
    let weather: WeatherService
    let notes = NotesStore()
    let downloads = DownloadMonitor()
    let airDrop = AirDropMonitor()
    let live = LiveActivityStore()
    let search = SearchService()
    let assistant: AssistantService

    init(prefs: Preferences) {
        calendar = CalendarService(prefs: prefs)
        pomodoro = PomodoroTimer(prefs: prefs)
        clipboard = ClipboardHistory(prefs: prefs)
        weather = WeatherService(prefs: prefs)
        assistant = AssistantService(prefs: prefs)
    }
}
