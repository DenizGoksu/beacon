import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Preferences.shared
    private lazy var player = NowPlayingService(prefs: prefs)
    private lazy var activities = ActivityCenter(prefs: prefs)
    private lazy var features = Features(prefs: prefs)
    private var island: IslandWindowController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
        startServices()
        let island = IslandWindowController(player: player, activities: activities, prefs: prefs, features: features)
        island.onOpenSettings = { [weak self] in self?.openSettings() }
        island.show()
        self.island = island
        setUpStatusItem()
        AppUpdater.shared.start()
        if !prefs.onboardingDone { showOnboarding() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        features.notes.save()
        features.mirror.stop()
        activities.stop()
        player.stop()
    }

    /// Dock simgesi yok; Finder'dan tekrar açılırsa ayarlar gösterilir.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    // MARK: Servisler

    private func startServices() {
        player.start()
        activities.isMirrorRunning = { [weak self] in self?.features.mirror.isRunning ?? false }
        activities.start()
        features.calendar.start()
        features.clipboard.start()
        features.weather.start()

        features.pomodoro.onFinish = { [weak self] mode in
            self?.activities.show(.timerFinished(mode))
            NSSound(named: "Glass")?.play()
        }
        features.calendar.onMeetingSoon = { [weak self] event in
            self?.activities.show(.meetingSoon(event))
        }

        let downloads = features.downloads
        downloads.isShowingAirDrop = { [weak self] in
            if case .airDrop = self?.activities.current { return true }
            return false
        }
        downloads.onProgress = { [weak self] name, fraction in
            guard let self, self.prefs.showDownloadActivity else { return }
            self.activities.showPassive(.download(name: name, fraction: fraction, finished: false))
        }
        downloads.onFinish = { [weak self] name in
            guard let self, self.prefs.showDownloadActivity else { return }
            self.activities.show(.download(name: name, fraction: 1, finished: true))
        }
        downloads.onAirDropProgress = { [weak self] name, fraction in
            guard let self, self.prefs.showAirDropActivity else { return }
            self.activities.airDropProgress(name: name, fraction: fraction)
        }
        downloads.onAirDropFinish = { [weak self] url in
            guard let self, self.prefs.showAirDropActivity else { return }
            self.activities.airDropFinished([url])
        }
        // İlerleme yayınlamayan AirDrop'lar için klasör izleyicisi yedek olarak çalışır.
        features.airDrop.onReceive = { [weak self] urls in
            guard let self, self.prefs.showAirDropActivity else { return }
            self.activities.airDropFinished(urls)
        }
        downloads.$folder
            .sink { [weak self] folder in self?.features.airDrop.watch(folder) }
            .store(in: &cancellables)

        features.live.onChange = { [weak self] live, change in
            guard let self, self.prefs.liveActivitiesAPI, change != .ended else { return }
            if change == .started || live.finished { self.activities.show(.live(live)) }
        }

        // Şarkı değişince kısa kart (ada kapalıyken).
        player.$track
            .map { $0?.id }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.prefs.showTrackChangeActivity, let track = self.player.track,
                          self.player.isPlaying, self.island?.model.isExpanded != true else { return }
                    self.activities.showPassive(.trackChanged(track))
                }
            }
            .store(in: &cancellables)
    }

    /// beacon://activity?... — betiklerden canlı etkinlik.
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              string.utf8.count <= 2048, let url = URL(string: string) else { return }
        guard prefs.liveActivitiesAPI else { return }
        _ = features.live.handle(url)
    }

    // MARK: Menü çubuğu

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Beacon")
        item.button?.image?.isTemplate = true
        statusItem = item
        rebuildMenu()
        prefs.$language.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.rebuildMenu() }
        }
        .store(in: &cancellables)
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem(L.t("Beacon Ayarları…", "Beacon Settings…"), symbol: "gearshape") { [weak self] in
            self?.openSettings()
        })
        menu.addItem(ClosureMenuItem(L.t("Güncellemeleri Denetle…", "Check for Updates…"), symbol: "arrow.down.circle") {
            AppUpdater.shared.checkForUpdates()
        })
        menu.addItem(ClosureMenuItem(L.t("Sorun Bildir…", "Report a Problem…"), symbol: "exclamationmark.bubble") {
            IssueReporter.open()
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(L.t("Beacon'dan Çık", "Quit Beacon"), symbol: "power") {
            NSApp.terminate(nil)
        })
        menu.items.last?.keyEquivalent = "q"
        statusItem?.menu = menu
    }

    // MARK: Pencereler

    func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(prefs: prefs, player: player, activities: activities, features: features)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = L.t("Beacon Ayarları", "Beacon Settings")
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showOnboarding() {
        let view = OnboardingView(prefs: prefs, calendar: features.calendar) { [weak self] in
            self?.prefs.onboardingDone = true
            self?.onboardingWindow?.close()
            self?.onboardingWindow = nil
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        onboardingWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
