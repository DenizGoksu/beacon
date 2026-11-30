import AppKit
import SwiftUI

/// README ve web sitesi için adanın hallerini sahte verilerle PNG olarak çizer.
/// `--render-previews <klasör> [tr|en]`
enum PreviewRenderer {
    /// Çizim sırasında animasyonlar ve gecikmeli yüklemeler atlanır.
    nonisolated(unsafe) static var isRendering = false

    /// İki renkli degrade örnek kapak.
    static func sampleArtwork(hues: (Double, Double), side: CGFloat = 300) -> NSImage {
        let image = NSImage(size: NSSize(width: side, height: side))
        image.lockFocus()
        let gradient = NSGradient(colors: [NSColor(hue: hues.0, saturation: 0.75, brightness: 0.9, alpha: 1),
                                           NSColor(hue: hues.1, saturation: 0.8, brightness: 0.55, alpha: 1)])
        gradient?.draw(in: NSRect(x: 0, y: 0, width: side, height: side), angle: -45)
        NSColor.white.withAlphaComponent(0.18).setFill()
        NSBezierPath(ovalIn: NSRect(x: side * 0.25, y: side * 0.25, width: side * 0.5, height: side * 0.5)).fill()
        image.unlockFocus()
        return image
    }

    static func run(folder: URL, turkish: Bool) {
        isRendering = true
        let prefs = Preferences(defaults: UserDefaults(suiteName: "dev.denizgoksu.Beacon.previews") ?? .standard)
        prefs.language = turkish ? .turkish : .english
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let features = Features(prefs: prefs)
        let player = NowPlayingService(prefs: prefs)
        player.applyPreview(source: .spotify,
                            track: Track(id: "p", title: "Gece Yarısı Sürüşü", artist: "Deniz & The Islands", album: "Neon",
                                         duration: 214, artworkURL: nil),
                            playing: true, position: 83, artwork: sampleArtwork(hues: (0.95, 0.07)))
        let activities = ActivityCenter(prefs: prefs)
        let geometry = NotchGeometry(screenFrame: CGRect(origin: .zero, size: Design.windowSize), hasNotch: true,
                                     notchSize: CGSize(width: 185, height: 32))
        let model = IslandViewModel(geometry: geometry, player: player, activities: activities, prefs: prefs, features: features)

        func render(_ name: String) {
            let view = ZStack(alignment: .top) {
                FakeDesktop(notch: geometry.notchSize)
                IslandView(model: model, player: player, activities: activities, prefs: prefs)
            }
            .frame(width: Design.windowSize.width, height: Design.windowSize.height)
            // ImageRenderer AppKit görünümlerini çizemiyor; pencerede olduğu gibi
            // NSHostingView ile çiz ve geçişlerin oturması için biraz bekle.
            let host = NSHostingView(rootView: view)
            host.frame = CGRect(origin: .zero, size: Design.windowSize)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = host
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
            host.layoutSubtreeIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                print("✗ \(name)")
                return
            }
            rep.size = host.bounds.size
            host.cacheDisplay(in: host.bounds, to: rep)
            guard let png = rep.representation(using: .png, properties: [:]) else {
                print("✗ \(name)")
                return
            }
            try? png.write(to: folder.appendingPathComponent("\(name).png"))
            print("✓ \(name).png")
        }

        let now = Date()
        let tr = turkish
        let track = Track(id: "p", title: "Gece Yarısı Sürüşü", artist: "Deniz & The Islands", album: "Neon Kıyılar",
                          duration: 214, artworkURL: nil)
        let blueArt = sampleArtwork(hues: (0.55, 0.7))
        let pinkArt = sampleArtwork(hues: (0.95, 0.07))
        func playing(_ isPlaying: Bool = true, art: NSImage? = nil) {
            player.applyPreview(source: .spotify, track: track, playing: isPlaying, position: 83, artwork: art ?? pinkArt)
        }
        func closed() { model.forcePreview(expanded: false); activities.forcePreview(nil) }
        func expanded(_ tab: IslandTab) { activities.forcePreview(nil); model.forcePreview(expanded: true, tab: tab) }
        func card(_ activity: Activity) { model.forcePreview(expanded: false); activities.forcePreview(activity) }
        let buds = HeadphoneBatteryLevels(left: 82, right: 79, caseLevel: 64, single: nil)

        // Müzik
        playing(); closed(); render("1-compact")
        let budsName = tr ? "Deniz'in AirPods Pro'su" : "Deniz's AirPods Pro"
        activities.forcePreviewHeadphones(HeadphoneStatus(name: budsName, kind: .airPodsPro, battery: buds))
        expanded(.music); render("2-expanded-playing")
        activities.forcePreviewHeadphones(nil)
        playing(false, art: blueArt); expanded(.music); render("3-expanded-paused")
        player.applyPreview(source: .spotify, track: nil, playing: false, position: 0, artwork: nil)
        expanded(.music); render("4-expanded-idle")
        playing()

        // Kısa kartlar
        card(.volume(level: 1, muted: false, symbol: "speaker.wave.3.fill")); render("5-volume")
        card(.volume(level: 0.35, muted: false, symbol: "airpodspro")); render("6-volume-airpods")
        card(.brightness(level: 0.8)); render("7-brightness")
        card(.battery(BatteryState(level: 81, isCharging: true, onPower: true))); render("8-charging")
        card(.lowBattery(BatteryState(level: 10, isCharging: false, onPower: false))); render("9-low-battery")
        card(.headphones(name: "Deniz (AirPods Pro 3)", kind: .airPodsPro, connected: true,
                         battery: HeadphoneBatteryLevels(left: 72, right: 68, caseLevel: 15, single: nil))); render("10-airpods")

        // Sekmeler
        let meeting = CalendarEvent(id: "2", title: tr ? "Haftalık plan toplantısı" : "Weekly planning", start: now.addingTimeInterval(2400),
                                    end: now.addingTimeInterval(4200), isAllDay: false, color: .blue,
                                    meetingLink: URL(string: "https://meet.google.com/abc"))
        features.calendar.applyPreview(events: [
            CalendarEvent(id: "1", title: tr ? "Tasarım incelemesi" : "Design review", start: now.addingTimeInterval(-600),
                          end: now.addingTimeInterval(1800), isAllDay: false, color: .orange, meetingLink: URL(string: "https://zoom.us/j/1")),
            meeting,
            CalendarEvent(id: "3", title: tr ? "Spor salonu" : "Gym", start: now.addingTimeInterval(9000),
                          end: now.addingTimeInterval(12600), isAllDay: false, color: .green, meetingLink: nil),
        ], eventDays: [3, 9, 14, 21, 28, 29])
        expanded(.calendar); render("11-calendar")
        features.pomodoro.applyPreview(mode: .work, phase: .running, remaining: 17 * 60 + 42)
        expanded(.timer); render("12-timer")
        features.shelf.clear(); expanded(.shelf); render("13-shelf-empty")
        features.shelf.add([URL(fileURLWithPath: "/System/Applications/Calculator.app"),
                            URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
                            URL(fileURLWithPath: "/etc/hosts")])
        expanded(.shelf); render("14-shelf")
        expanded(.mirror); render("15-mirror")
        features.pomodoro.applyPreview(mode: .work, phase: .running, remaining: 24 * 60 + 5)
        player.applyPreview(source: .spotify, track: nil, playing: false, position: 0, artwork: nil)
        closed(); render("16-compact-timer")
        features.pomodoro.applyPreview(mode: .work, phase: .idle, remaining: 25 * 60)
        playing()
        card(.meetingSoon(CalendarEvent(id: "m", title: meeting.title, start: now.addingTimeInterval(299), end: now.addingTimeInterval(2100),
                                        isAllDay: false, color: .blue, meetingLink: meeting.meetingLink))); render("17-meeting-soon")
        card(.timerFinished(.work)); render("18-timer-finished")

        let notesIcon = ImageTools.rasterize(NSWorkspace.shared.icon(forFile: "/System/Applications/Notes.app"), side: 14)
        let safariIcon = ImageTools.rasterize(NSWorkspace.shared.icon(forFile: "/Applications/Safari.app"), side: 14)
        features.clipboard.applyPreview([
            ClipboardItem(content: .text("git commit -m \"Beacon v0.5: \(tr ? "pano geçmişi" : "clipboard history")\""),
                          date: now.addingTimeInterval(-20), appName: nil, appBundleID: nil, appIcon: notesIcon),
            ClipboardItem(content: .image(sampleArtwork(hues: (0.62, 0.8))), date: now.addingTimeInterval(-300),
                          appName: nil, appBundleID: nil, appIcon: nil),
            ClipboardItem(content: .text("https://github.com/DenizGoksu/beacon"), date: now.addingTimeInterval(-900),
                          appName: "Safari", appBundleID: nil, appIcon: safariIcon, pinned: true),
            ClipboardItem(content: .text(tr ? "Toplantı notları: tasarım incelemesi perşembe 14:00, demo için ekran kaydı hazırlanacak."
                                            : "Meeting notes: design review Thursday 2pm, record a demo beforehand."),
                          date: now.addingTimeInterval(-3700), appName: nil, appBundleID: nil, appIcon: notesIcon),
        ])
        expanded(.history); render("19-history")
        features.notes.applyPreview(tr ? "Yarın:\n• Beacon README'ye ekran görüntüleri\n• Portföy sitesine proje kartı\n• Hafta sonu: SwiftUI animasyonları"
                                       : "Tomorrow:\n• Screenshots for the Beacon README\n• Project card for the portfolio\n• Weekend: SwiftUI animations")
        expanded(.notes); render("20-notes")
        prefs.weatherEnabled = true
        features.weather.applyPreview(WeatherNow(city: tr ? "İstanbul" : "London", temperature: 18, code: 2, isDay: true))
        player.applyPreview(source: .spotify, track: nil, playing: false, position: 0, artwork: nil)
        expanded(.music); render("21-idle-weather")
        activities.forcePreviewHeadphones(HeadphoneStatus(name: budsName, kind: .airPodsPro,
                                                          battery: HeadphoneBatteryLevels(left: 82, right: 79, caseLevel: 64, single: nil)))
        expanded(.music); render("43-idle-headphones")
        activities.forcePreviewHeadphones(HeadphoneStatus(name: "Sony WH-1000XM6", kind: .generic, battery: HeadphoneBatteryLevels()))
        expanded(.music); render("44-idle-headphones-no-battery")
        playing(); expanded(.music); render("45-playing-headphones-no-battery")
        activities.forcePreviewHeadphones(nil)
        player.applyPreview(source: .spotify, track: nil, playing: false, position: 0, artwork: nil)
        playing()

        // Görünüm
        prefs.islandStyle = .tinted; expanded(.music); render("22-theme-tinted")
        prefs.islandStyle = .glass; prefs.rimLight = true; playing(art: blueArt); expanded(.music); render("23-theme-glass-rim")
        prefs.islandStyle = .black; prefs.rimLight = false; playing()

        card(.download(name: "Xcode.xip", fraction: 0.64, finished: false)); render("24-download")
        card(.mediaInUse(.camera)); render("25-mic-camera")
        let saved = (prefs.calendarEnabled, prefs.pomodoroEnabled, prefs.assistantEnabled)
        prefs.calendarEnabled = false; prefs.pomodoroEnabled = false; prefs.assistantEnabled = false
        expanded(.music); render("26-fewer-tabs")
        (prefs.calendarEnabled, prefs.pomodoroEnabled, prefs.assistantEnabled) = saved

        card(.trackChanged(track)); render("27-track-changed")
        card(.audioOutput(name: tr ? "Deniz'in AirPods Pro'su" : "Deniz's AirPods Pro", symbol: "airpodspro")); render("28-audio-output")
        let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        card(.airDrop(AirDropTransfer(files: [finder], fraction: 1, phase: .expanded))); render("29-airdrop")
        let build = LiveActivity(id: "build", title: tr ? "Derleniyor" : "Building", subtitle: tr ? "Beacon · 214/342 dosya" : "Beacon · 214/342 files",
                                 symbol: "hammer.fill", tint: .blue, progress: 0.62, ttl: 600)
        features.live.applyPreview(build)
        card(.live(build)); render("30-live-activity")
        player.applyPreview(source: .spotify, track: nil, playing: false, position: 0, artwork: nil)
        closed(); render("31-compact-live")
        playing()

        // Arama
        features.search.applyPreview(query: "hes", apps: [tr ? "Hesaplar" : "Accounts", tr ? "Hesap Makinesi" : "Calculator"])
        expanded(.search); render("32-search")
        features.search.applyPreview(query: "128*3,5", apps: [])
        expanded(.search); render("33-search-calc")
        features.search.applyPreview(query: "", apps: [])
        expanded(.search); render("34-search-empty")

        // AirDrop
        card(.airDrop(AirDropTransfer(files: [finder, URL(fileURLWithPath: "/etc/hosts"),
                                              URL(fileURLWithPath: "/System/Applications/Calculator.app")], fraction: 1, phase: .expanded)))
        render("35-airdrop-multiple")
        card(.airDrop(AirDropTransfer(files: [], fraction: 0.45, phase: .receiving))); render("36-airdrop-receiving")
        card(.airDrop(AirDropTransfer(files: [finder], fraction: 1, phase: .done))); render("37-airdrop-done")
        card(.headphones(name: "AirPods Pro", kind: .airPodsPro, connected: true,
                         battery: HeadphoneBatteryLevels(left: 76, right: nil, caseLevel: nil, single: nil))); render("38-airpods-one-bud")

        // Asistan
        features.assistant.applyPreview(turns: [(tr ? "İstanbul'dan Ankara'ya trenle kaç saat sürer?" : "How long is the train from Istanbul to Ankara?",
                                                 tr ? "Yüksek hızlı trenle (YHT) yaklaşık **4,5 saat** sürer. Söğütlüçeşme ya da Pendik'ten kalkan seferler genelde daha hızlıdır."
                                                    : "About **4.5 hours** on the high-speed train (YHT). Departures from Söğütlüçeşme or Pendik are usually faster.")])
        expanded(.assistant); render("39-claude-answer")
        features.assistant.applyPreview(turns: [], status: .listening,
                                        transcript: tr ? "Yarın sabah için bir yağmurluk almalı mıyım" : "Should I bring a raincoat tomorrow morning")
        expanded(.assistant); render("40-claude-listening")
        features.assistant.applyPreview(turns: [])
        expanded(.assistant); render("41-claude-empty")
        features.assistant.applyPreview(turns: [], hasKey: false)
        expanded(.assistant); render("42-claude-no-key")
    }
}

/// Önizlemelerde adanın arkasındaki sahte masaüstü ve menü çubuğu.
struct FakeDesktop: View {
    let notch: CGSize

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.16, green: 0.2, blue: 0.42), Color(red: 0.55, green: 0.32, blue: 0.5),
                                    Color(red: 0.95, green: 0.6, blue: 0.45)],
                           startPoint: .top, endPoint: .bottom)
            HStack(spacing: 16) {
                Image(systemName: "apple.logo")
                Text("Finder").fontWeight(.semibold)
                Text(L.t("Dosya", "File"))
                Text(L.t("Düzen", "Edit"))
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text(Date(), format: .dateTime.hour().minute())
            }
            .font(.system(size: 12))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: notch.height)
            .background(Color.black.opacity(0.25))
            Rectangle().fill(.black).frame(width: notch.width, height: notch.height)
        }
    }
}
