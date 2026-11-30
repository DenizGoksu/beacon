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

        model.forcePreview(expanded: false)
        render("compact")
        for tab in [IslandTab.music, .assistant, .calendar, .timer, .shelf] {
            model.forcePreview(expanded: true, tab: tab)
            render("expanded-\(tab.rawValue)")
        }
        model.forcePreview(expanded: false)
        activities.forcePreview(.volume(level: 0.6, muted: false, symbol: "speaker.wave.2.fill"))
        render("volume")
        activities.forcePreview(.headphones(name: "AirPods Pro", kind: .airPodsPro, connected: true,
                                    battery: HeadphoneBatteryLevels(left: 80, right: 75, caseLevel: 40, single: nil)))
        render("headphones")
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
