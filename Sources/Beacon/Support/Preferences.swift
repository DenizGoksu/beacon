import Combine
import Foundation

/// Uygulamanın dili. "Sistem" seçiliyse macOS'un tercih ettiği dile bakılır.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, turkish, english
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L.t("Sistem", "System")
        case .turkish: return "Türkçe"
        case .english: return "English"
        }
    }
}

/// Adanın görünümü.
enum IslandStyle: String, CaseIterable, Identifiable {
    /// Klasik siyah; çentikle kusursuz birleşir.
    case black
    /// Buzlu cam; arkadaki masaüstü hafifçe görünür.
    case glass
    /// Çalan şarkının kapak rengiyle hafifçe boyanır.
    case tinted
    var id: String { rawValue }
}

/// Apple'ın kendi Dynamic Island'ı olan Mac'lerde (macOS 27 + dokunmatik MacBook Pro) ne yapılacağı.
enum SystemIslandMode: String, CaseIterable, Identifiable {
    case automatic, alwaysShow, hideOnBuiltIn
    var id: String { rawValue }
}

enum SearchHotkey: String, CaseIterable, Identifiable {
    case off, optionSpace, controlOptionSpace
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return L.t("Kapalı", "Off")
        case .optionSpace: return "⌥ Space"
        case .controlOptionSpace: return "⌃⌥ Space"
        }
    }

    /// Başlıktaki rozet: "⌥ Boşluk".
    var badge: String {
        switch self {
        case .off: return ""
        case .optionSpace: return L.t("⌥ Boşluk", "⌥ Space")
        case .controlOptionSpace: return L.t("⌃⌥ Boşluk", "⌃⌥ Space")
        }
    }
}

enum ClipboardHotkey: String, CaseIterable, Identifiable {
    case off, controlOptionV, shiftCommandV
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return L.t("Kapalı", "Off")
        case .controlOptionV: return "⌃⌥V"
        case .shiftCommandV: return "⇧⌘V"
        }
    }
}

enum AssistantHotkey: String, CaseIterable, Identifiable {
    case off, controlOptionC, controlOptionA
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return L.t("Kapalı", "Off")
        case .controlOptionC: return "⌃⌥C"
        case .controlOptionA: return "⌃⌥A"
        }
    }
}

/// Basit iki dilli metin yardımcısı. Metinler kodun içinde yan yana durur; böylece
/// bir dilde eksik çeviri kalmaz ve derleyici ikisini birlikte denetler.
enum L {
    static func t(_ turkish: String, _ english: String) -> String {
        Preferences.shared.isTurkish ? turkish : english
    }
}

/// Tüm kullanıcı ayarları. UserDefaults'ta saklanır; her değişiklik hemen yazılır.
///
/// Anahtar adları eski sürümlerle uyumludur (ör. asistan ayarları hâlâ "claude…"
/// anahtarlarında): kullanıcı güncellediğinde ayarları kaybolmaz.
final class Preferences: ObservableObject {
    static let shared = Preferences()

    private let defaults: UserDefaults

    // MARK: Genel

    @Published var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: Key.hoverDelay) } }
    @Published var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Key.haptics) } }
    @Published var showOnNonNotchDisplays: Bool { didSet { defaults.set(showOnNonNotchDisplays, forKey: Key.showOnNonNotchDisplays) } }
    @Published var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: Key.language) } }
    @Published var swipeTabs: Bool { didSet { defaults.set(swipeTabs, forKey: Key.swipeTabs) } }
    @Published var systemIslandMode: SystemIslandMode { didSet { defaults.set(systemIslandMode.rawValue, forKey: Key.systemIslandMode) } }

    // MARK: Müzik

    @Published var spotifyEnabled: Bool { didSet { defaults.set(spotifyEnabled, forKey: Key.spotify) } }
    @Published var appleMusicEnabled: Bool { didSet { defaults.set(appleMusicEnabled, forKey: Key.appleMusic) } }
    @Published var showTrackChangeActivity: Bool { didSet { defaults.set(showTrackChangeActivity, forKey: Key.showTrackChangeActivity) } }
    @Published var trackCardDuration: Double {
        didSet { defaults.set(trackCardDuration, forKey: Key.trackCardDuration) }
    }
    static let trackCardDurationRange: ClosedRange<Double> = 1.5...8

    // MARK: Görünüm

    @Published var islandStyle: IslandStyle { didSet { defaults.set(islandStyle.rawValue, forKey: Key.islandStyle) } }
    @Published var rimLight: Bool { didSet { defaults.set(rimLight, forKey: Key.rimLight) } }
    @Published var adaptiveGlow: Bool { didSet { defaults.set(adaptiveGlow, forKey: Key.adaptiveGlow) } }
    @Published var showWaveform: Bool { didSet { defaults.set(showWaveform, forKey: Key.showWaveform) } }

    // MARK: Canlı etkinlikler

    @Published var showVolumeActivity: Bool { didSet { defaults.set(showVolumeActivity, forKey: Key.showVolumeActivity) } }
    @Published var showBrightnessActivity: Bool { didSet { defaults.set(showBrightnessActivity, forKey: Key.showBrightnessActivity) } }
    @Published var showPowerActivity: Bool { didSet { defaults.set(showPowerActivity, forKey: Key.showPowerActivity) } }
    @Published var showHeadphoneActivity: Bool { didSet { defaults.set(showHeadphoneActivity, forKey: Key.showHeadphoneActivity) } }
    @Published var headphoneBattery: Bool { didSet { defaults.set(headphoneBattery, forKey: Key.headphoneBattery) } }
    @Published var showMediaInUseActivity: Bool { didSet { defaults.set(showMediaInUseActivity, forKey: Key.showMediaInUseActivity) } }
    @Published var showDownloadActivity: Bool { didSet { defaults.set(showDownloadActivity, forKey: Key.showDownloadActivity) } }
    @Published var showOutputActivity: Bool { didSet { defaults.set(showOutputActivity, forKey: Key.showOutputActivity) } }
    @Published var showAirDropActivity: Bool { didSet { defaults.set(showAirDropActivity, forKey: Key.showAirDropActivity) } }
    @Published var liveActivitiesAPI: Bool { didSet { defaults.set(liveActivitiesAPI, forKey: Key.liveActivitiesAPI) } }

    // MARK: Sistem göstergesi

    @Published var replaceVolumeHUD: Bool { didSet { defaults.set(replaceVolumeHUD, forKey: Key.replaceVolumeHUD) } }
    @Published var replaceBrightnessHUD: Bool { didSet { defaults.set(replaceBrightnessHUD, forKey: Key.replaceBrightnessHUD) } }
    var replacesAnySystemHUD: Bool { replaceVolumeHUD || replaceBrightnessHUD }

    // MARK: Sekmeler

    @Published var searchEnabled: Bool { didSet { defaults.set(searchEnabled, forKey: Key.searchEnabled) } }
    @Published var searchHotkey: SearchHotkey { didSet { defaults.set(searchHotkey.rawValue, forKey: Key.searchHotkey) } }
    @Published var calendarEnabled: Bool { didSet { defaults.set(calendarEnabled, forKey: Key.calendar) } }
    @Published var meetingReminder: Bool { didSet { defaults.set(meetingReminder, forKey: Key.meetingReminder) } }
    @Published var pomodoroEnabled: Bool { didSet { defaults.set(pomodoroEnabled, forKey: Key.pomodoro) } }
    @Published var workMinutes: Int { didSet { defaults.set(workMinutes, forKey: Key.workMinutes) } }
    @Published var breakMinutes: Int { didSet { defaults.set(breakMinutes, forKey: Key.breakMinutes) } }
    @Published var notesEnabled: Bool { didSet { defaults.set(notesEnabled, forKey: Key.notes) } }
    @Published var shelfEnabled: Bool { didSet { defaults.set(shelfEnabled, forKey: Key.shelf) } }
    @Published var mirrorEnabled: Bool { didSet { defaults.set(mirrorEnabled, forKey: Key.mirror) } }
    @Published var historyEnabled: Bool { didSet { defaults.set(historyEnabled, forKey: Key.history) } }
    @Published var clipboardCapture: Bool { didSet { defaults.set(clipboardCapture, forKey: Key.clipboardCapture) } }
    @Published var clipboardHotkey: ClipboardHotkey { didSet { defaults.set(clipboardHotkey.rawValue, forKey: Key.clipboardHotkey) } }
    /// Pano geçmişine hiç kaydedilmeyecek uygulamaların paket kimlikleri.
    /// Şifre yöneticileri her durumda zaten atlanır; bu liste kullanıcının eklediği ek uygulamalardır.
    @Published var clipboardExcludedApps: [String] {
        didSet { defaults.set(clipboardExcludedApps, forKey: Key.clipboardExcludedApps) }
    }
    @Published var weatherEnabled: Bool { didSet { defaults.set(weatherEnabled, forKey: Key.weather) } }
    @Published var weatherCity: String { didSet { defaults.set(weatherCity, forKey: Key.weatherCity) } }
    @Published var weatherFahrenheit: Bool { didSet { defaults.set(weatherFahrenheit, forKey: Key.weatherFahrenheit) } }

    /// Sekmelerin adadaki sırası (kapalı sekmeler de listede yerini korur).
    @Published var tabOrder: [IslandTab] { didSet { defaults.set(tabOrder.map(\.rawValue), forKey: Key.tabOrder) } }
    /// Beacon küçülünce dönülecek sekme; nil ise son kullanılan sekmede kalır.
    @Published var homeTab: IslandTab? { didSet { defaults.set(homeTab?.rawValue, forKey: Key.homeTab) } }

    // MARK: Asistan

    @Published var assistantEnabled: Bool { didSet { defaults.set(assistantEnabled, forKey: Key.assistantEnabled) } }
    @Published var aiProvider: AIProvider { didSet { defaults.set(aiProvider.rawValue, forKey: Key.aiProvider) } }
    /// Sağlayıcı başına seçili model kimliği. Yalnızca `setAIModel` ile, doğrulanarak değişir.
    @Published private(set) var aiModels: [String: String] { didSet { defaults.set(aiModels, forKey: Key.aiModels) } }
    @Published var assistantHotkey: AssistantHotkey { didSet { defaults.set(assistantHotkey.rawValue, forKey: Key.assistantHotkey) } }
    @Published var assistantVoiceOnHotkey: Bool { didSet { defaults.set(assistantVoiceOnHotkey, forKey: Key.assistantVoiceOnHotkey) } }
    @Published var assistantSpeaksAnswers: Bool { didSet { defaults.set(assistantSpeaksAnswers, forKey: Key.assistantSpeaksAnswers) } }

    // MARK: İlk açılış

    /// Karşılama ekranı gösterildi mi (bir kez).
    @Published var onboardingDone: Bool { didSet { defaults.set(onboardingDone, forKey: Key.onboardingDone) } }

    // MARK: -

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        Self.migrateLegacyKeys(in: defaults)

        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) as? Bool ?? fallback
        }
        func double(_ key: String, _ fallback: Double, in range: ClosedRange<Double>) -> Double {
            guard let value = defaults.object(forKey: key) as? Double, value.isFinite else { return fallback }
            return min(max(value, range.lowerBound), range.upperBound)
        }
        func int(_ key: String, _ fallback: Int, in range: ClosedRange<Int>) -> Int {
            guard let value = defaults.object(forKey: key) as? Int else { return fallback }
            return min(max(value, range.lowerBound), range.upperBound)
        }
        func choice<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            defaults.string(forKey: key).flatMap(T.init(rawValue:)) ?? fallback
        }

        hoverDelay = double(Key.hoverDelay, 0.08, in: 0...0.6)
        hapticsEnabled = bool(Key.haptics, true)
        showOnNonNotchDisplays = bool(Key.showOnNonNotchDisplays, false)
        language = choice(Key.language, AppLanguage.system)
        swipeTabs = bool(Key.swipeTabs, true)
        systemIslandMode = choice(Key.systemIslandMode, SystemIslandMode.automatic)

        spotifyEnabled = bool(Key.spotify, true)
        appleMusicEnabled = bool(Key.appleMusic, true)
        showTrackChangeActivity = bool(Key.showTrackChangeActivity, true)
        trackCardDuration = double(Key.trackCardDuration, 3, in: Self.trackCardDurationRange)

        islandStyle = choice(Key.islandStyle, IslandStyle.black)
        rimLight = bool(Key.rimLight, false)
        adaptiveGlow = bool(Key.adaptiveGlow, true)
        showWaveform = bool(Key.showWaveform, true)

        showVolumeActivity = bool(Key.showVolumeActivity, true)
        showBrightnessActivity = bool(Key.showBrightnessActivity, true)
        showPowerActivity = bool(Key.showPowerActivity, true)
        showHeadphoneActivity = bool(Key.showHeadphoneActivity, true)
        headphoneBattery = bool(Key.headphoneBattery, true)
        showMediaInUseActivity = bool(Key.showMediaInUseActivity, true)
        showDownloadActivity = bool(Key.showDownloadActivity, true)
        showOutputActivity = bool(Key.showOutputActivity, true)
        showAirDropActivity = bool(Key.showAirDropActivity, true)
        liveActivitiesAPI = bool(Key.liveActivitiesAPI, true)

        replaceVolumeHUD = bool(Key.replaceVolumeHUD, false)
        replaceBrightnessHUD = bool(Key.replaceBrightnessHUD, false)

        searchEnabled = bool(Key.searchEnabled, true)
        searchHotkey = choice(Key.searchHotkey, SearchHotkey.optionSpace)
        calendarEnabled = bool(Key.calendar, true)
        meetingReminder = bool(Key.meetingReminder, true)
        pomodoroEnabled = bool(Key.pomodoro, true)
        workMinutes = int(Key.workMinutes, 25, in: 1...120)
        breakMinutes = int(Key.breakMinutes, 5, in: 1...60)
        notesEnabled = bool(Key.notes, true)
        shelfEnabled = bool(Key.shelf, true)
        mirrorEnabled = bool(Key.mirror, true)
        historyEnabled = bool(Key.history, true)
        // Gizlilik: pano kaydı varsayılan olarak kapalıdır.
        clipboardCapture = bool(Key.clipboardCapture, false)
        clipboardHotkey = choice(Key.clipboardHotkey, ClipboardHotkey.controlOptionV)
        clipboardExcludedApps = (defaults.stringArray(forKey: Key.clipboardExcludedApps) ?? [])
            .filter(Self.isValidBundleID)
        weatherEnabled = bool(Key.weather, false)
        weatherCity = String((defaults.string(forKey: Key.weatherCity) ?? "").prefix(Self.maxCityLength))
        weatherFahrenheit = bool(Key.weatherFahrenheit, false)

        tabOrder = Self.completeTabOrder(defaults.stringArray(forKey: Key.tabOrder) ?? [])
        homeTab = defaults.string(forKey: Key.homeTab).flatMap(IslandTab.init(rawValue:))

        assistantEnabled = bool(Key.assistantEnabled, false)
        aiProvider = choice(Key.aiProvider, AIProvider.claude)
        aiModels = (defaults.dictionary(forKey: Key.aiModels) as? [String: String] ?? [:])
            .filter { AIProvider(rawValue: $0.key) != nil && AIProvider.isValidModelID($0.value) }
        assistantHotkey = choice(Key.assistantHotkey, AssistantHotkey.controlOptionC)
        assistantVoiceOnHotkey = bool(Key.assistantVoiceOnHotkey, true)
        assistantSpeaksAnswers = bool(Key.assistantSpeaksAnswers, false)

        // Önceki sürümleri kullananlar karşılama ekranını görmesin: Sparkle ilk
        // açılışta "SUHasLaunchedBefore" yazar, eski kurulumlarda bu anahtar vardır.
        let usedBefore = ["SUHasLaunchedBefore", Key.tabOrder, Key.homeTab, "downloadsFolderBookmark"]
            .contains { defaults.object(forKey: $0) != nil }
        onboardingDone = bool(Key.onboardingDone, usedBefore)
    }

    // MARK: Dil

    var isTurkish: Bool {
        switch language {
        case .turkish: return true
        case .english: return false
        case .system: return Locale.preferredLanguages.first?.hasPrefix("tr") ?? false
        }
    }

    var locale: Locale { Locale(identifier: isTurkish ? "tr_TR" : "en_US") }

    // MARK: Sekme sırası

    /// Kayıtlı sırayı tamamlar: bilinmeyenler atılır, eksik sekmeler sona eklenir.
    static func completeTabOrder(_ saved: [String]) -> [IslandTab] {
        var order: [IslandTab] = []
        for raw in saved {
            if let tab = IslandTab(rawValue: raw), !order.contains(tab) { order.append(tab) }
        }
        for tab in IslandTab.allCases where !order.contains(tab) { order.append(tab) }
        return order
    }

    func moveTab(_ tab: IslandTab, by offset: Int) {
        guard let index = tabOrder.firstIndex(of: tab) else { return }
        let target = index + offset
        guard tabOrder.indices.contains(target) else { return }
        tabOrder.swapAt(index, target)
    }

    func resetTabOrder() { tabOrder = IslandTab.allCases }

    // MARK: Asistan modeli

    func aiModel(for provider: AIProvider) -> String {
        aiModels[provider.rawValue] ?? provider.defaultModel
    }

    /// Geçersiz bir model adı kaydedilmez (yalnızca harf, rakam ve - . _).
    func setAIModel(_ model: String, for provider: AIProvider) {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == provider.defaultModel {
            aiModels[provider.rawValue] = nil
        } else if AIProvider.isValidModelID(trimmed) {
            aiModels[provider.rawValue] = trimmed
        }
    }

    // MARK: Pano hariç tutma

    static let maxCityLength = 80
    static let maxExcludedApps = 50

    /// Paket kimliği gibi görünen (ör. com.example.App) kısa metinler.
    nonisolated static func isValidBundleID(_ id: String) -> Bool {
        guard (3...155).contains(id.count), id.contains(".") else { return false }
        return id.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" || $0 == "_" }
            && id.allSatisfy(\.isASCII)
    }

    func excludeFromClipboard(_ bundleID: String) {
        guard Self.isValidBundleID(bundleID), !clipboardExcludedApps.contains(bundleID),
              clipboardExcludedApps.count < Self.maxExcludedApps else { return }
        clipboardExcludedApps.append(bundleID)
    }

    func includeInClipboard(_ bundleID: String) {
        clipboardExcludedApps.removeAll { $0 == bundleID }
    }

    // MARK: Anahtarlar

    private enum Key {
        static let hoverDelay = "hoverDelay"
        static let haptics = "hapticsEnabled"
        static let showOnNonNotchDisplays = "showOnNonNotchDisplays"
        static let language = "language"
        static let swipeTabs = "swipeTabs"
        static let systemIslandMode = "systemIslandMode"
        static let spotify = "spotifyEnabled"
        static let appleMusic = "appleMusicEnabled"
        static let showTrackChangeActivity = "showTrackChangeActivity"
        static let trackCardDuration = "trackCardDuration"
        static let islandStyle = "islandStyle"
        static let rimLight = "rimLight"
        static let adaptiveGlow = "adaptiveGlow"
        static let showWaveform = "showWaveform"
        static let showVolumeActivity = "showVolumeActivity"
        static let showBrightnessActivity = "showBrightnessActivity"
        static let showPowerActivity = "showPowerActivity"
        static let showHeadphoneActivity = "showHeadphoneActivity"
        static let headphoneBattery = "headphoneBattery"
        static let showMediaInUseActivity = "showMediaInUseActivity"
        static let showDownloadActivity = "showDownloadActivity"
        static let showOutputActivity = "showOutputActivity"
        static let showAirDropActivity = "showAirDropActivity"
        static let liveActivitiesAPI = "liveActivitiesAPI"
        static let replaceVolumeHUD = "replaceVolumeHUD"
        static let replaceBrightnessHUD = "replaceBrightnessHUD"
        static let legacyReplaceSystemHUD = "replaceSystemHUD"
        static let searchEnabled = "searchEnabled"
        static let searchHotkey = "searchHotkey"
        static let calendar = "calendarEnabled"
        static let meetingReminder = "meetingReminder"
        static let pomodoro = "pomodoroEnabled"
        static let workMinutes = "pomodoroWorkMinutes"
        static let breakMinutes = "pomodoroBreakMinutes"
        static let notes = "notesEnabled"
        static let shelf = "shelfEnabled"
        static let mirror = "mirrorEnabled"
        static let history = "historyEnabled"
        static let clipboardCapture = "clipboardCapture"
        static let clipboardHotkey = "clipboardHotkey"
        static let clipboardExcludedApps = "clipboardExcludedApps"
        static let weather = "weatherEnabled"
        static let weatherCity = "weatherCity"
        static let weatherFahrenheit = "weatherFahrenheit"
        static let tabOrder = "tabOrder"
        static let homeTab = "homeTab"
        static let assistantEnabled = "claudeEnabled"
        static let aiProvider = "aiProvider"
        static let aiModels = "aiModels"
        static let legacyClaudeModel = "claudeModel"
        static let assistantHotkey = "claudeHotkey"
        static let assistantVoiceOnHotkey = "claudeVoiceOnHotkey"
        static let assistantSpeaksAnswers = "claudeSpeaksAnswers"
        static let onboardingDone = "onboardingDone"
    }

    /// Eski sürümlerin anahtarlarını yenilerine taşır (bir kez).
    private static func migrateLegacyKeys(in defaults: UserDefaults) {
        if let legacy = defaults.object(forKey: Key.legacyReplaceSystemHUD) as? Bool {
            if defaults.object(forKey: Key.replaceVolumeHUD) == nil { defaults.set(legacy, forKey: Key.replaceVolumeHUD) }
            if defaults.object(forKey: Key.replaceBrightnessHUD) == nil { defaults.set(legacy, forKey: Key.replaceBrightnessHUD) }
            defaults.removeObject(forKey: Key.legacyReplaceSystemHUD)
        }
        if let legacy = defaults.string(forKey: Key.legacyClaudeModel) {
            var models = defaults.dictionary(forKey: Key.aiModels) as? [String: String] ?? [:]
            if models[AIProvider.claude.rawValue] == nil {
                switch legacy {
                case "sonnet": models[AIProvider.claude.rawValue] = "claude-sonnet-5-5"
                case "haiku": models[AIProvider.claude.rawValue] = "claude-haiku-5-5"
                default: break
                }
            }
            defaults.set(models, forKey: Key.aiModels)
            defaults.removeObject(forKey: Key.legacyClaudeModel)
        }
    }
}
