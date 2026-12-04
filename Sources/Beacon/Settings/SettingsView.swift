import ServiceManagement
import SwiftUI

/// Ayarlar penceresi: solda bölümler, sağda seçili bölümün ayarları.
struct SettingsView: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var player: NowPlayingService
    @ObservedObject var activities: ActivityCenter
    let features: Features

    @State private var page: SettingsPage = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: $page) { page in
                Label(page.title, systemImage: page.symbol)
                    .tag(page)
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            detail
                .navigationTitle(page.title)
        }
        .frame(width: 760, height: 560)
        .environment(\.locale, prefs.locale)
    }

    @ViewBuilder
    private var detail: some View {
        switch page {
        case .general: GeneralPage(prefs: prefs)
        case .appearance: AppearancePage(prefs: prefs, features: features)
        case .music: MusicPage(prefs: prefs, player: player)
        case .tabs: TabsPage(prefs: prefs, features: features)
        case .activities: ActivitiesPage(prefs: prefs, downloads: features.downloads, live: features.live)
        case .systemHUD: SystemHUDPage(prefs: prefs, activities: activities)
        case .privacy: PrivacyPage(player: player, calendar: features.calendar, clipboard: features.clipboard)
        case .about: AboutPage()
        }
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, appearance, music, tabs, activities, systemHUD, privacy, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return L.t("Genel", "General")
        case .appearance: return L.t("Görünüm", "Appearance")
        case .music: return L.t("Müzik", "Music")
        case .tabs: return L.t("Sekmeler", "Tabs")
        case .activities: return L.t("Canlı etkinlikler", "Live activities")
        case .systemHUD: return L.t("Sistem göstergesi", "System indicator")
        case .privacy: return L.t("Gizlilik ve izinler", "Privacy")
        case .about: return L.t("Hakkında", "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintbrush"
        case .music: return "music.note"
        case .tabs: return "square.grid.2x2"
        case .activities: return "bell.badge"
        case .systemHUD: return "speaker.wave.2"
        case .privacy: return "hand.raised"
        case .about: return "info.circle"
        }
    }
}

/// Tüm sayfalarda ortak açıklama metni.
private struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }
}

// MARK: - Genel

private struct GeneralPage: View {
    @ObservedObject var prefs: Preferences
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle(L.t("Girişte başlat", "Launch at login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
                Picker(L.t("Dil", "Language"), selection: $prefs.language) {
                    Text(L.t("Sistem", "System")).tag(AppLanguage.system)
                    Text("Türkçe").tag(AppLanguage.turkish)
                    Text("English").tag(AppLanguage.english)
                }
            }
            Section(L.t("Etkileşim", "Interaction")) {
                LabeledContent(L.t("Açılma gecikmesi", "Hover delay")) {
                    HStack {
                        Slider(value: $prefs.hoverDelay, in: 0...0.6, step: 0.02).frame(width: 160)
                        Text(String(format: L.t("%.2f sn", "%.2f s"), prefs.hoverDelay))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                Toggle(L.t("İki parmakla kaydırarak sekme değiştir", "Swipe with two fingers to switch tabs"), isOn: $prefs.swipeTabs)
                Toggle(L.t("Dokunsal geri bildirim", "Haptic feedback"), isOn: $prefs.hapticsEnabled)
                Toggle(L.t("Çentiksiz ekranlarda da göster", "Show on displays without a notch"), isOn: $prefs.showOnNonNotchDisplays)
            }
            Section {
                Picker(L.t("Ada kapanınca", "When the island closes"), selection: $prefs.homeTab) {
                    Text(L.t("Son sekmede kalsın", "Stay on the last tab")).tag(IslandTab?.none)
                    Divider()
                    ForEach(prefs.tabOrder) { tab in
                        Label(L.t("\(tab.title) sekmesine dön", "Return to \(tab.title)"), systemImage: tab.symbol).tag(IslandTab?.some(tab))
                    }
                }
            } footer: {
                Footnote(L.t("Örneğin pano kısayoluyla bir şey kopyaladıktan sonra ada bir dahaki açılışta pano yerine seçtiğin sekmeyle açılır.",
                             "For example, after copying something with the clipboard shortcut, the island next opens on the tab you choose instead of the clipboard."))
            }
            Section {
                Picker(L.t("Apple'ın Dynamic Island'ı olan Mac'te", "On Macs with Apple's Dynamic Island"), selection: $prefs.systemIslandMode) {
                    Text(L.t("Otomatik algıla", "Detect automatically")).tag(SystemIslandMode.automatic)
                    Text(L.t("Beacon'ı her zaman göster", "Always show Beacon")).tag(SystemIslandMode.alwaysShow)
                    Text(L.t("Dahili ekranda gizle", "Hide on built-in display")).tag(SystemIslandMode.hideOnBuiltIn)
                }
                LabeledContent(L.t("Bu Mac", "This Mac")) {
                    Text(systemIslandDetected ? L.t("Apple'ın adası algılandı", "Apple's island detected")
                                              : L.t("Çentikli ekran (Apple'ın adası yok)", "Notched display (no Apple island)"))
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Footnote(L.t("Yeni dokunmatik MacBook Pro'larda macOS 27'nin kendi Dynamic Island'ı aynı yerde durur. Çakışmamak için Beacon orada dahili ekrandan çekilir; harici ekranlarda çalışmaya devam eder (yukarıdaki \"çentiksiz ekranlar\" ayarı açıksa).",
                             "On the new touchscreen MacBook Pro, macOS 27's own Dynamic Island sits in the same spot. To avoid overlapping, Beacon steps aside on the built-in display and keeps working on external displays (if \"displays without a notch\" is on)."))
            }
        }
        .formStyle(.grouped)
    }

    private var systemIslandDetected: Bool {
        NSScreen.screens.contains(where: SystemIsland.isPresent(on:))
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

// MARK: - Görünüm

private struct AppearancePage: View {
    @ObservedObject var prefs: Preferences
    let features: Features

    var body: some View {
        Form {
            Section {
                LiveIslandPreview(prefs: prefs, features: features)
                    .frame(height: 190)
                    .listRowInsets(EdgeInsets())
            }
            Section(L.t("Tema", "Theme")) {
                HStack(spacing: 12) {
                    ForEach(IslandStyle.allCases) { style in
                        ThemeCard(style: style, selected: prefs.islandStyle == style) {
                            withAnimation(Design.content) { prefs.islandStyle = style }
                        }
                    }
                }
                .padding(.vertical, 4)
                Toggle(L.t("Parlak kenar", "Rim light"), isOn: $prefs.rimLight.animation(Design.content))
                Toggle(L.t("Kapak rengine uyan parıltı", "Glow matching album art"), isOn: $prefs.adaptiveGlow.animation(Design.content))
                Toggle(L.t("Ses dalgası animasyonu", "Waveform animation"), isOn: $prefs.showWaveform)
            }
        }
        .formStyle(.grouped)
    }
}

/// Ayarlar değiştikçe anında güncellenen, açık haldeki ada önizlemesi.
private struct LiveIslandPreview: View {
    @ObservedObject var prefs: Preferences
    @StateObject private var holder: Holder

    init(prefs: Preferences, features: Features) {
        self.prefs = prefs
        _holder = StateObject(wrappedValue: Holder(prefs: prefs, features: features))
    }

    @MainActor
    final class Holder: ObservableObject {
        let model: IslandViewModel

        init(prefs: Preferences, features: Features) {
            let player = NowPlayingService(prefs: prefs)
            player.applyPreview(
                source: .spotify,
                track: Track(id: "settings", title: "Gece Yarısı Sürüşü", artist: "Deniz & The Islands", album: "Neon Kıyılar", duration: 214, artworkURL: nil),
                playing: true, position: 83, artwork: PreviewRenderer.sampleArtwork(hues: (0.95, 0.07))
            )
            let geometry = NotchGeometry(screenFrame: CGRect(origin: .zero, size: Design.windowSize), hasNotch: true,
                                         notchSize: CGSize(width: 185, height: 32))
            model = IslandViewModel(geometry: geometry, player: player, activities: ActivityCenter(prefs: prefs), prefs: prefs, features: features)
            model.forcePreview(expanded: true)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / Design.windowSize.width, proxy.size.height / 250)
            ZStack(alignment: .top) {
                FakeDesktop(notch: holder.model.geometry.notchSize)
                IslandView(model: holder.model, player: holder.model.player, activities: holder.model.activities, prefs: prefs)
                    .allowsHitTesting(false)
            }
            .frame(width: Design.windowSize.width, height: 250, alignment: .top)
            .clipped()
            .scaleEffect(scale, anchor: .top)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .environment(\.colorScheme, .dark)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct ThemeCard: View {
    let style: IslandStyle
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(swatch)
                    .frame(height: 46)
                    .overlay(
                        UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6)
                            .fill(.black)
                            .frame(width: 34, height: 9),
                        alignment: .top
                    )
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1))
                Text(title).font(.caption).foregroundStyle(selected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        switch style {
        case .black: return L.t("Siyah", "Black")
        case .glass: return L.t("Buzlu cam", "Frosted glass")
        case .tinted: return L.t("Kapak rengi", "Album color")
        }
    }

    private var swatch: AnyShapeStyle {
        switch style {
        case .black: return AnyShapeStyle(Color.black)
        case .glass: return AnyShapeStyle(LinearGradient(colors: [.black, Color(white: 0.32)], startPoint: .top, endPoint: .bottom))
        case .tinted: return AnyShapeStyle(LinearGradient(colors: [.black, Color(red: 0.75, green: 0.2, blue: 0.3)], startPoint: .top, endPoint: .bottom))
        }
    }
}

// MARK: - Müzik

private struct MusicPage: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var player: NowPlayingService

    var body: some View {
        Form {
            Section {
                Toggle("Spotify", isOn: $prefs.spotifyEnabled)
                Toggle(L.t("Apple Müzik", "Apple Music"), isOn: $prefs.appleMusicEnabled)
                Toggle(L.t("Şarkı değişince kısa kart göster", "Show a card when the song changes"), isOn: $prefs.showTrackChangeActivity)
                LabeledContent(L.t("Kartın süresi", "Card duration")) {
                    HStack {
                        Slider(value: $prefs.trackCardDuration, in: Preferences.trackCardDurationRange, step: 0.5).frame(width: 160)
                        Text(String(format: L.t("%.1f sn", "%.1f s"), prefs.trackCardDuration))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                .disabled(!prefs.showTrackChangeActivity)
                .padding(.leading, 26)
            } footer: {
                Footnote(L.t("Beacon yalnızca çalan şarkı bilgisini okumak ve oynat/duraklat gibi komutlar için bu iki uygulamayla konuşur.",
                             "Beacon only talks to these two apps to read what's playing and to send play/pause commands."))
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Sekmeler

private struct TabsPage: View {
    @ObservedObject var prefs: Preferences
    let features: Features

    var body: some View {
        Form {
            Section {
                TabOrderList(prefs: prefs)
            } header: {
                HStack {
                    Text(L.t("Sıra", "Order"))
                    Spacer()
                    Button(L.t("Varsayılana döndür", "Reset to default")) { withAnimation { prefs.resetTabOrder() } }
                        .buttonStyle(.link)
                        .font(.caption)
                        .disabled(prefs.tabOrder == IslandTab.allCases)
                }
            } footer: {
                Footnote(L.t("Adadaki sekmeler bu sırayla dizilir. Oklarla ya da sürükleyerek değiştir; kapalı sekmeler soluk görünür.",
                             "Tabs appear on the island in this order. Change it with the arrows or by dragging; disabled tabs are dimmed."))
            }
            Section {
                Toggle(isOn: $prefs.searchEnabled) { Label(L.t("Arama", "Search"), systemImage: IslandTab.search.symbol) }
                Picker(L.t("Kısayol", "Shortcut"), selection: $prefs.searchHotkey) {
                    ForEach(SearchHotkey.allCases) { Text($0.title).tag($0) }
                }
                .disabled(!prefs.searchEnabled)
                .padding(.leading, 26)
            } footer: {
                Footnote(L.t("Uygulamaları açar, hesap yapar (sonuç panoya kopyalanır) ve Beacon sekmelerine geçer. Yazdıkların hiçbir yere gönderilmez; yalnızca \"web'de ara\"yı seçersen tarayıcıda açılır. Kısayol başka bir uygulamada kullanılıyorsa çalışmaz; o zaman diğerini seç.",
                             "Opens apps, does math (the result is copied) and jumps to Beacon tabs. What you type is never sent anywhere; it only opens in your browser if you pick \"search the web\". If another app already uses the shortcut, pick the other one."))
            }
            AssistantSettings(prefs: prefs, assistant: features.assistant)
            Section {
                Toggle(isOn: $prefs.calendarEnabled) { Label(L.t("Takvim", "Calendar"), systemImage: IslandTab.calendar.symbol) }
                Toggle(L.t("Toplantıdan 5 dk önce hatırlat", "Remind 5 min before meetings"), isOn: $prefs.meetingReminder)
                    .disabled(!prefs.calendarEnabled)
                    .padding(.leading, 26)
            }
            Section {
                Toggle(isOn: $prefs.pomodoroEnabled) { Label(L.t("Zamanlayıcı", "Timer"), systemImage: IslandTab.timer.symbol) }
                if prefs.pomodoroEnabled {
                    Stepper(value: $prefs.workMinutes, in: 1...120) {
                        Text(L.t("Odak süresi: \(prefs.workMinutes) dk", "Focus: \(prefs.workMinutes) min"))
                    }
                    .padding(.leading, 26)
                    Stepper(value: $prefs.breakMinutes, in: 1...60) {
                        Text(L.t("Mola süresi: \(prefs.breakMinutes) dk", "Break: \(prefs.breakMinutes) min"))
                    }
                    .padding(.leading, 26)
                }
            }
            Section {
                Toggle(isOn: $prefs.notesEnabled) { Label(L.t("Notlar", "Notes"), systemImage: IslandTab.notes.symbol) }
                Toggle(isOn: $prefs.shelfEnabled) { Label(L.t("Dosya rafı", "File shelf"), systemImage: IslandTab.shelf.symbol) }
                Toggle(isOn: $prefs.mirrorEnabled) { Label(L.t("Kamera aynası", "Camera mirror"), systemImage: IslandTab.mirror.symbol) }
            }
            Section {
                Toggle(isOn: $prefs.historyEnabled) { Label(L.t("Pano ve ekran görüntüsü geçmişi", "Clipboard & screenshot history"), systemImage: IslandTab.history.symbol) }
                Toggle(L.t("Panoyu kaydet", "Record clipboard"), isOn: $prefs.clipboardCapture)
                    .disabled(!prefs.historyEnabled)
                    .padding(.leading, 26)
                FolderRow(title: L.t("Ekran görüntüsü klasörü", "Screenshot folder"), folder: features.screenshots)
                    .padding(.leading, 26)
                ExcludedAppsRow(prefs: prefs)
                    .disabled(!prefs.historyEnabled)
                    .padding(.leading, 26)
            } footer: {
                Footnote(L.t("Pano geçmişi varsayılan olarak kapalıdır, yalnızca bellekte tutulur ve şifre uygulamalarından kopyalananları kaydetmez. Listedeki uygulamalardan kopyalananlar da kaydedilmez; adadaki bir karta sağ tıklayarak da ekleyebilirsin.",
                             "Clipboard history is off by default, kept only in memory, and skips anything copied from password managers. Copies from the apps listed here are skipped too; you can also add one by right-clicking a card on the island."))
            }
            Section {
                Toggle(isOn: $prefs.weatherEnabled) { Label(L.t("Hava durumu", "Weather"), systemImage: "cloud.sun") }
                TextField(L.t("Şehir", "City"), text: $prefs.weatherCity, prompt: Text(L.t("ör. İstanbul", "e.g. London")))
                    .disabled(!prefs.weatherEnabled)
                    .padding(.leading, 26)
                Toggle(L.t("Fahrenhayt kullan", "Use Fahrenheit"), isOn: $prefs.weatherFahrenheit)
                    .disabled(!prefs.weatherEnabled)
                    .padding(.leading, 26)
            } footer: {
                Footnote(L.t("Konum izni istenmez; yalnızca yazdığın şehir adı Open-Meteo'ya gönderilir (ücretsiz, hesap gerektirmez). Hiçbir şey çalmıyorken saatin altında görünür.",
                             "No location permission: only the city you type is sent to Open-Meteo (free, no account). Shown under the clock when nothing is playing."))
            }
        }
        .formStyle(.grouped)
    }
}

/// Ekran görüntüsü klasörü satırı.
private struct FolderRow: View {
    let title: String
    @ObservedObject var folder: ScreenshotFolder

    var body: some View {
        LabeledContent(title) {
            HStack {
                Text(folder.folder?.lastPathComponent ?? L.t("Seçilmedi", "Not chosen")).foregroundStyle(.secondary)
                Button(folder.folder == nil ? L.t("Seç…", "Choose…") : L.t("Değiştir…", "Change…")) { folder.chooseFolder() }
                if folder.folder != nil {
                    Button(L.t("Unut", "Forget")) { folder.forget() }
                }
            }
        }
    }
}

// MARK: - Canlı etkinlikler

private struct ActivitiesPage: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var downloads: DownloadMonitor
    let live: LiveActivityStore
    @State private var copied = false

    private static let example = "beacon-activity start build --title \"Derleniyor\" --symbol hammer.fill --progress 40"

    var body: some View {
        Form {
            Section {
                Toggle(L.t("Ses seviyesi", "Volume"), isOn: $prefs.showVolumeActivity)
                Toggle(L.t("Ekran parlaklığı", "Display brightness"), isOn: $prefs.showBrightnessActivity)
                Toggle(L.t("Şarj ve düşük pil", "Charging and low battery"), isOn: $prefs.showPowerActivity)
            }
            Section {
                Toggle(L.t("Ses çıkışı değişince", "Audio output changes"), isOn: $prefs.showOutputActivity)
            } footer: {
                Footnote(L.t("Ses hoparlörden kulaklığa, ekrana ya da AirPlay'e geçince hangi cihazdan çaldığını gösterir.",
                             "Shows which device is playing when audio moves between speakers, headphones, a display or AirPlay."))
            }
            Section {
                Toggle(L.t("Kulaklık bağlantısı", "Headphone connection"), isOn: $prefs.showHeadphoneActivity)
                Toggle(L.t("AirPods pil seviyeleri", "AirPods battery levels"), isOn: $prefs.headphoneBattery)
                    .disabled(!prefs.showHeadphoneActivity)
            } footer: {
                Footnote(L.t("AirPods pil seviyeleri için macOS bir kez Bluetooth izni ister. Beacon yalnızca bağlı kulaklığın pil bilgisini okur; hiçbir cihaza bağlanmaz.",
                             "AirPods battery levels require a one-time Bluetooth permission. Beacon only reads the connected headphones' battery; it never connects to devices."))
            }
            Section {
                Toggle(L.t("Mikrofon ve kamera kullanımı", "Microphone and camera use"), isOn: $prefs.showMediaInUseActivity)
            } footer: {
                Footnote(L.t("Bir uygulama mikrofonu ya da kamerayı açınca adada kısa bir uyarı çıkar. Beacon yalnızca cihazın açık olup olmadığına bakar; ses ya da görüntü almaz.",
                             "When an app turns on the mic or camera, a short alert appears. Beacon only checks whether the device is on; it never receives audio or video."))
            }
            Section {
                Toggle(L.t("İndirme ilerlemesi", "Download progress"), isOn: $prefs.showDownloadActivity)
                Toggle(L.t("AirDrop ile gelen dosyalar", "Files received via AirDrop"), isOn: $prefs.showAirDropActivity)
                if downloads.folder == nil && (prefs.showDownloadActivity || prefs.showAirDropActivity) {
                    // Kum havuzu: klasör seçilmeden ikisi de çalışamaz; sessizce kapalı kalmasın.
                    Label(L.t("İndirilenler klasörü okunamadı; bunlar için klasörü seç.",
                              "Couldn't read your Downloads folder; choose it for these to work."),
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.callout)
                }
                LabeledContent(L.t("İndirilenler klasörü", "Downloads folder")) {
                    HStack {
                        Text(downloads.folder?.lastPathComponent ?? L.t("Seçilmedi", "Not chosen")).foregroundStyle(.secondary)
                        Button(downloads.folder == nil ? L.t("Seç…", "Choose…") : L.t("Değiştir…", "Change…")) { downloads.chooseFolder() }
                        if downloads.isScoped {
                            Button(L.t("Varsayılana dön", "Use default")) { downloads.forget() }
                        }
                    }
                }
                .disabled(!prefs.showDownloadActivity && !prefs.showAirDropActivity)
            } footer: {
                Footnote(L.t("Tarayıcıların macOS'a bildirdiği ilerleme gösterilir (Finder'daki ilerleme çubuklarıyla aynı). AirDrop ile gelen dosya için \"Aç\" ve \"Rafa ekle\" butonlu bir kart çıkar; Beacon yalnızca dosyanın AirDrop etiketine bakar, içeriğini okumaz. Klasör yalnızca okunur.",
                             "Shows the progress browsers report to macOS (the same as Finder's progress bars). Files received via AirDrop get a card with \"Open\" and \"Add to shelf\"; Beacon only checks the file's AirDrop tag, never its contents. The folder is read-only."))
            }
            Section {
                Toggle(L.t("Diğer uygulamalardan canlı etkinlikler", "Live activities from other apps"), isOn: $prefs.liveActivitiesAPI)
                if prefs.liveActivitiesAPI {
                    HStack {
                        Text(Self.example)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(2)
                        Spacer()
                        Button(copied ? L.t("Kopyalandı", "Copied") : L.t("Kopyala", "Copy")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Self.example, forType: .string)
                            copied = true
                        }
                        Button(L.t("Dene", "Try it")) { runDemo() }
                    }
                }
            } footer: {
                Footnote(L.t("Betikler ve uygulamalar `beacon://activity` adresiyle ya da Beacon.app içindeki `beacon-activity` aracıyla adada ilerleme gösterebilir: derleme, yükleme, uzun komutlar… Etkinlikler yalnızca metin ve simge içerir; hiçbir buton ya da bağlantı açmaz.",
                             "Scripts and apps can show progress in the island through `beacon://activity` URLs or the `beacon-activity` tool inside Beacon.app: builds, uploads, long commands… Activities only contain text and a symbol; they never open buttons or links."))
            }
        }
        .formStyle(.grouped)
    }
}

extension ActivitiesPage {
    /// Ayarlardan denemek için: birkaç saniyede dolan sahte bir derleme.
    fileprivate func runDemo() {
        let base = "beacon://activity"
        live.handle(URL(string: "\(base)/start?id=beacon-demo&title=\(L.t("Derleniyor", "Building").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")&subtitle=Beacon&symbol=hammer.fill&tint=blue&progress=0")!)
        for step in 1...5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step) * 1.2) {
                if step < 5 {
                    live.handle(URL(string: "\(base)/update?id=beacon-demo&progress=\(step * 20)")!)
                } else {
                    live.handle(URL(string: "\(base)/end?id=beacon-demo&subtitle=\(L.t("Bitti", "Done").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")!)
                }
            }
        }
    }
}

// MARK: - Sistem göstergesi

private struct SystemHUDPage: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var activities: ActivityCenter

    var body: some View {
        Form {
            Section {
                Toggle(L.t("macOS ses göstergesini gizle", "Hide the macOS volume indicator"), isOn: $prefs.replaceVolumeHUD)
                Toggle(L.t("macOS parlaklık göstergesini gizle", "Hide the macOS brightness indicator"), isOn: $prefs.replaceBrightnessHUD)
                if prefs.replacesAnySystemHUD {
                    LabeledContent(L.t("Erişilebilirlik izni", "Accessibility permission")) {
                        if activities.keyPermission {
                            Label(L.t("Verildi", "Granted"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Button(L.t("Ayarları aç", "Open Settings")) { SystemSettings.open(.accessibility) }
                        }
                    }
                }
            } footer: {
                Footnote(L.t(
                    "Ses ve parlaklık tuşlarına basıldığında macOS'un göstergesi yerine yalnızca Beacon'ınki görünür. Bunun için Erişilebilirlik izni gerekir. Beacon yalnızca ses ve ekran parlaklığı tuşlarını işler; harf ve diğer tuşlar koda hiç ulaşmaz, hiçbir tuş kaydedilmez.",
                    "When you press the volume or brightness keys, only Beacon's indicator appears instead of macOS's. This requires Accessibility permission. Beacon only handles the volume and display brightness keys; letters and other keys never reach its code and nothing is recorded."
                ))
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Gizlilik

/// Beacon'ın istediği yetkiler ve her birinin nedeni.
private struct EntitlementsSection: View {
    private var rows: [(String, String)] {
        [("app-sandbox", L.t("Beacon macOS'un kum havuzunda çalışır; yalnızca izin verilen kaynaklara erişebilir.",
                             "Beacon runs in the macOS sandbox and can only reach what it's allowed to.")),
         ("apple-events", L.t("Yalnızca Spotify ve Müzik'e, çalan şarkıyı okumak ve oynat/duraklat için.",
                              "Only to Spotify and Music, to read the current track and play/pause.")),
         ("calendars", L.t("Yaklaşan etkinlikleri OKUMAK için; hiçbir etkinlik değiştirilmez.",
                           "To READ upcoming events; nothing is ever changed.")),
         ("camera", L.t("Yalnızca kamera aynası için; \"Aynayı aç\" demeden kamera açılmaz, görüntü kaydedilmez.",
                        "Only for the camera mirror; it never turns on until you tap \"Open mirror\", and nothing is recorded.")),
         ("audio-input", L.t("Yalnızca asistana sesle soru sorarken (isteğe bağlı). Ses kaydedilmez, yalnızca yazıya dökülür.",
                             "Only when you ask the assistant by voice (optional). Audio isn't recorded, only transcribed.")),
         ("bluetooth", L.t("Yalnızca bağlı kulaklığın pil seviyesini OKUMAK için (kapatılabilir).",
                           "Only to READ your headphones' battery level (can be turned off).")),
         ("network.client", L.t("Yalnızca giden bağlantı: kapak görselleri, hava durumu, güncellemeler ve (açıksa) seçtiğin yapay zeka sağlayıcısı. Gelen bağlantı yok.",
                                "Outgoing only: artwork, weather, updates and (if on) your chosen AI provider. No incoming connections.")),
         ("files.user-selected", L.t("Yalnızca senin seçtiğin İndirilenler ve ekran görüntüsü klasörlerini OKUMAK ve bu seçimi hatırlamak için.",
                                     "Only to READ the Downloads and screenshot folders you pick, and remember that choice.")),
         ("mach-lookup", L.t("Yalnızca Sparkle'ın güncellemeyi kuran kendi servisine bağlanmak için.",
                             "Only to reach Sparkle's own installer service for updates."))]
    }

    var body: some View {
        Section {
            ForEach(rows, id: \.0) { key, why in
                VStack(alignment: .leading, spacing: 2) {
                    Text(key).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    Text(why).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        } header: {
            Text(L.t("Beacon'ın ihtiyaç duyduğu en az yetkiler. Her biri neden gerekli:", "The minimum entitlements Beacon needs, and why:"))
        } footer: {
            Footnote(L.t("Bunların dışında dosya sistemi (sürükle-bırak ve seçilen klasör dışında), konum, kişiler, ekran kaydı vb. hiçbir ek yetki istenmez.",
                         "Beyond these, Beacon asks for nothing else: no file system access (beyond drag and drop and chosen folders), location, contacts, screen recording and so on."))
        }
    }
}

/// Sekme sırası: oklarla ya da sürükleyerek.
private struct TabOrderList: View {
    @ObservedObject var prefs: Preferences

    var body: some View {
        List {
            ForEach(prefs.tabOrder) { tab in
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                    Label(tab.title, systemImage: tab.symbol)
                    Spacer()
                    Button { withAnimation { prefs.moveTab(tab, by: -1) } } label: { Image(systemName: "chevron.up") }
                        .buttonStyle(.borderless)
                        .disabled(prefs.tabOrder.first == tab)
                    Button { withAnimation { prefs.moveTab(tab, by: 1) } } label: { Image(systemName: "chevron.down") }
                        .buttonStyle(.borderless)
                        .disabled(prefs.tabOrder.last == tab)
                }
                .opacity(tab.isEnabled(in: prefs) ? 1 : 0.4)
            }
            .onMove { source, destination in prefs.tabOrder.move(fromOffsets: source, toOffset: destination) }
        }
        .frame(height: CGFloat(prefs.tabOrder.count) * 28 + 8)
        .scrollDisabled(true)
    }
}

private struct PrivacyPage: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var calendar: CalendarService
    @ObservedObject var clipboard: ClipboardHistory

    var body: some View {
        Form {
            Section(L.t("Otomasyon", "Automation")) {
                ForEach(PlayerSource.allCases, id: \.self) { source in
                    LabeledContent(source.displayName) { accessLabel(for: source) }
                }
                HStack {
                    Button(L.t("Otomasyon ayarlarını aç", "Open Automation settings")) { SystemSettings.open(.automation) }
                    Button(L.t("Tekrar dene", "Retry")) { player.retryAccess() }
                }
            }
            Section {
                LabeledContent(L.t("Takvim", "Calendar")) {
                    status(calendar.access == .granted, denied: calendar.access == .denied, anchor: .calendars)
                }
                LabeledContent(L.t("Kamera", "Camera")) {
                    let access = CameraMirror.currentAccess()
                    status(access == .granted, denied: access == .denied, anchor: .camera)
                }
                LabeledContent(L.t("Pano", "Clipboard")) {
                    status(clipboard.access == .allowed, denied: clipboard.access == .denied || clipboard.access == .ask, anchor: .pasteboard)
                }
                LabeledContent(L.t("Erişilebilirlik", "Accessibility")) {
                    status(MediaKeyInterceptor.hasPermission, denied: false, anchor: .accessibility)
                }
            } header: {
                Text(L.t("İzinler", "Permissions"))
            } footer: {
                Footnote(L.t(
                    "Beacon hiçbir veri toplamaz. İnternete yalnızca Spotify kapak görselleri, güncelleme denetimi ve (açıksa) hava durumu ile yapay zeka asistanı için çıkar; asistana yalnızca senin yazdığın ya da söylediğin soru, kendi anahtarınla seçtiğin sağlayıcıya gider. Ses, parlaklık, pil, takvim, kamera, pano ve not verileri cihazda kalır; hiçbir kamera görüntüsü kaydedilmez.",
                    "Beacon collects nothing. It only goes online for Spotify album art, update checks and, if enabled, the weather and the AI assistant; the assistant only sends the question you type or say, with your own key, to the provider you chose. Volume, brightness, battery, calendar, camera, clipboard and notes data never leave the device, and no camera frame is ever recorded."
                ))
            }
            EntitlementsSection()
        }
        .formStyle(.grouped)
        .onAppear { clipboard.refreshAccess() }
    }

    @ViewBuilder
    private func status(_ granted: Bool, denied: Bool, anchor: SystemSettings.Pane) -> some View {
        if granted {
            Label(L.t("İzin verildi", "Allowed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        } else if denied {
            Button(L.t("Ayarları aç", "Open Settings")) { SystemSettings.open(anchor) }
        } else {
            Text(L.t("Sorulmadı", "Not requested")).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func accessLabel(for source: PlayerSource) -> some View {
        switch player.access[source] ?? .unknown {
        case .granted:
            Label(L.t("İzin verildi", "Allowed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .denied:
            Label(L.t("İzin reddedildi", "Denied"), systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .unknown:
            Text(source.isRunning ? L.t("Bekleniyor", "Pending") : L.t("Uygulama açık değil", "Not running"))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Hakkında

private struct AboutPage: View {
    @ObservedObject private var updater = AppUpdater.shared

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Beacon").font(.title.bold())
            Text(L.t("Sürüm \(version)", "Version \(version)")).foregroundStyle(.secondary)
            Text(L.t("Mac çentiği için ücretsiz ve açık kaynak Dynamic Island.", "A free, open-source Dynamic Island for the Mac notch."))
                .foregroundStyle(.secondary)
            VStack(spacing: 8) {
                Toggle(L.t("Güncellemeleri otomatik denetle", "Automatically check for updates"), isOn: $updater.automaticallyChecks)
                Button(L.t("Güncellemeleri Denetle…", "Check for Updates…")) { updater.checkForUpdates() }
                    .disabled(!updater.canCheck)
                HStack(spacing: 14) {
                    Button(L.t("Sorun Bildir…", "Report a Problem…")) { IssueReporter.open() }
                    Link(L.t("GitHub'da gör", "View on GitHub"), destination: IssueReporter.repository)
                }
            }
            .padding(.top, 10)
            Text("© 2026 Murat Deniz Demir · MIT").font(.caption).foregroundStyle(.tertiary).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}

// MARK: - Yapay zeka asistanı

private struct AssistantSettings: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var assistant: AssistantService
    @State private var keyInput = ""
    @State private var customModel = ""

    private var provider: AIProvider { prefs.aiProvider }
    private var model: String { prefs.aiModel(for: provider) }
    private static let custom = "__custom__"

    var body: some View {
        Section {
            Toggle(isOn: $prefs.assistantEnabled) { Label(L.t("Yapay zeka asistanı", "AI assistant"), systemImage: IslandTab.assistant.symbol) }
            Group {
                Picker(L.t("Sağlayıcı", "Provider"), selection: $prefs.aiProvider) {
                    ForEach(AIProvider.allCases) { provider in
                        Text(assistant.hasKey(for: provider) ? "\(provider.title)  ✓" : provider.title).tag(provider)
                    }
                }
                keyRow
                Picker(L.t("Model", "Model"), selection: modelSelection) {
                    ForEach(provider.presets) { Text($0.title).tag($0.id) }
                    Divider()
                    Text(L.t("Diğer…", "Other…")).tag(Self.custom)
                }
                if !provider.presets.contains(where: { $0.id == model }) || modelSelection.wrappedValue == Self.custom {
                    LabeledContent(L.t("Model adı", "Model name")) {
                        TextField(provider.defaultModel, text: $customModel)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 220)
                            .onSubmit { prefs.setAIModel(customModel, for: provider) }
                    }
                }
                Picker(L.t("Kısayol", "Shortcut"), selection: $prefs.assistantHotkey) {
                    ForEach(AssistantHotkey.allCases) { Text($0.title).tag($0) }
                }
                Toggle(L.t("Kısayola basınca hemen dinle", "Start listening on shortcut"), isOn: $prefs.assistantVoiceOnHotkey)
                Toggle(L.t("Sesli sorulara sesli yanıt ver", "Read answers aloud for voice questions"), isOn: $prefs.assistantSpeaksAnswers)
            }
            .disabled(!prefs.assistantEnabled)
            .padding(.leading, 26)
        } footer: {
            Footnote(L.t("İsteğe bağlıdır ve varsayılan olarak kapalıdır. Seçtiğin şirketten kendi API anahtarını alırsın; kullanım ücreti o hesaptan düşer. Anahtarlar yalnızca bu Mac'in Anahtar Zinciri'nde saklanır. Sorduğun yazı yalnızca seçtiğin şirkete (\(provider.company)) gider ve o şirketin gizlilik koşulları geçerlidir; Beacon pano, dosya ya da ekran içeriği göndermez. ChatGPT ve Grok'tan yanıtları saklamamalarını isteriz (store: false). Sohbet yalnızca bellekte tutulur; sağlayıcı değişince ya da Beacon kapanınca silinir. Sesle sorarken konuşman macOS'un konuşma tanımasıyla yazıya dökülür (dil destekliyorsa Mac'in üzerinde, değilse Apple'ın sunucusunda); ses kaydedilmez.",
                         "Optional and off by default. You get your own API key from the company you pick; usage is billed to that account. Keys are stored only in this Mac's Keychain. Your question text goes only to the company you choose (\(provider.company)) under its privacy terms; Beacon never sends clipboard, file or screen content. ChatGPT and Grok are asked not to store answers (store: false). The chat lives only in memory and is erased when you switch providers or quit Beacon. Voice questions are transcribed by macOS speech recognition (on this Mac when the language supports it, otherwise on Apple's servers); audio is never saved."))
        }
        .onAppear { syncCustomModel() }
        .onChange(of: prefs.aiProvider) { _, _ in
            keyInput = ""
            syncCustomModel()
        }
    }

    @ViewBuilder
    private var keyRow: some View {
        LabeledContent(L.t("\(provider.company) API anahtarı", "\(provider.company) API key")) {
            if assistant.hasKey {
                HStack(spacing: 8) {
                    Label(L.t("Anahtar Zinciri'nde", "In Keychain"), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Button(L.t("Sil", "Remove"), role: .destructive) { assistant.deleteKey() }
                }
            } else {
                HStack(spacing: 8) {
                    SecureField(provider.keyPlaceholder, text: $keyInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 200)
                        .onSubmit(save)
                    Button(L.t("Kaydet", "Save"), action: save)
                        .disabled(keyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    Link(L.t("Anahtar al", "Get a key"), destination: provider.keyPage)
                }
            }
        }
    }

    /// Hazır modellerden biri ya da "Diğer" (elle yazılan ad).
    private var modelSelection: Binding<String> {
        Binding(
            get: { provider.presets.contains { $0.id == model } && customModel.isEmpty ? model : Self.custom },
            set: { selection in
                if selection == Self.custom {
                    customModel = model
                } else {
                    customModel = ""
                    prefs.setAIModel(selection, for: provider)
                }
            }
        )
    }

    private func syncCustomModel() {
        customModel = provider.presets.contains { $0.id == model } ? "" : model
    }

    private func save() {
        assistant.saveKey(keyInput)
        keyInput = ""
    }
}


/// Pano geçmişinin kaydetmeyeceği uygulamalar.
private struct ExcludedAppsRow: View {
    @ObservedObject var prefs: Preferences

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L.t("Kaydedilmeyen uygulamalar", "Apps to skip"))
                Spacer()
                Button(L.t("Uygulama ekle…", "Add App…"), action: chooseApp)
            }
            if prefs.clipboardExcludedApps.isEmpty {
                Text(L.t("Henüz yok", "None yet"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(prefs.clipboardExcludedApps, id: \.self) { bundleID in
                HStack(spacing: 8) {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 18, height: 18)
                        Text(FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
                    } else {
                        Image(systemName: "app.dashed").frame(width: 18, height: 18)
                        Text(bundleID).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        prefs.includeInClipboard(bundleID)
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help(L.t("Listeden çıkar", "Remove from list"))
                }
            }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.message = L.t("Kopyaladıkları kaydedilmeyecek uygulamaları seç.", "Choose apps whose copies shouldn't be saved.")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let bundleID = Bundle(url: url)?.bundleIdentifier { prefs.excludeFromClipboard(bundleID) }
        }
    }
}
