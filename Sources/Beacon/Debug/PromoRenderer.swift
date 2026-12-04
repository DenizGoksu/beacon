import AppKit
import AVFoundation
import SwiftUI

/// Tanıtım videosu: Beacon'ın gerçek arayüzünü sahte verilerle kare kare çizer ve
/// H.264 MP4 olarak yazar. Adanın haller arasındaki geçişi (şekil büyür, içerik
/// yer değiştirir) burada elle canlandırılır; ImageRenderer SwiftUI animasyonlarını
/// zamanla oynatmaz.
///
/// `--render-promo <dosya.mp4> [tr|en] [vertical|horizontal]`
@MainActor
enum PromoRenderer {
    static let fps = 30

    enum Format {
        case vertical, horizontal
        /// Çizim noktası cinsinden boyut; çıktı 2 katı piksel.
        var size: CGSize { self == .vertical ? CGSize(width: 540, height: 960) : CGSize(width: 960, height: 540) }
    }

    /// `stills`: video yerine yalnızca bu saniyelerdeki kareler PNG olarak yazılır.
    static func run(output: URL, turkish: Bool, format: Format, stills: [Double] = []) {
        PreviewRenderer.isRendering = true
        // Komut satırından çalışınca paket simgesi yok; karşılama ekranı doğru simgeyi göstersin.
        if let icon = PromoAssets.icon { NSApplication.shared.applicationIconImage = icon }
        let prefs = Preferences.shared
        let saved = (prefs.language, prefs.assistantEnabled, prefs.calendarEnabled, prefs.pomodoroEnabled, prefs.shelfEnabled,
                     prefs.islandStyle, prefs.rimLight, prefs.tabOrder, prefs.headphoneBattery)
        defer {
            (prefs.language, prefs.assistantEnabled, prefs.calendarEnabled, prefs.pomodoroEnabled, prefs.shelfEnabled,
             prefs.islandStyle, prefs.rimLight, prefs.tabOrder, prefs.headphoneBattery) = saved
        }
        prefs.language = turkish ? .turkish : .english
        prefs.assistantEnabled = true
        prefs.calendarEnabled = true
        prefs.pomodoroEnabled = true
        prefs.shelfEnabled = true
        prefs.islandStyle = .black
        prefs.rimLight = false
        prefs.tabOrder = IslandTab.allCases
        prefs.headphoneBattery = true

        let story = Story(turkish: turkish)
        if !stills.isEmpty {
            try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            for time in stills {
                let view = PromoFrame(frame: story.frame(at: time), format: format, turkish: turkish)
                    .frame(width: format.size.width, height: format.size.height)
                    .environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { continue }
                try? png.write(to: output.appendingPathComponent(String(format: "%05.2f.png", time)))
            }
            return
        }
        let pixels = CGSize(width: format.size.width * 2, height: format.size.height * 2)
        guard let writer = VideoWriter(url: output, size: pixels, fps: fps) else {
            print("✗ video dosyası açılamadı: \(output.path)")
            return
        }
        let total = Int(story.duration * Double(fps))
        for index in 0..<total {
            let time = Double(index) / Double(fps)
            let frame = story.frame(at: time)
            let view = PromoFrame(frame: frame, format: format, turkish: turkish)
                .frame(width: format.size.width, height: format.size.height)
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage else { continue }
            writer.append(image, at: index)
            if index % fps == 0 { print("  \(index / fps)/\(Int(story.duration)) sn") }
        }
        writer.finish()
        print("✓ \(output.path)")
    }
}

// MARK: - Senaryo

/// Bir karede gösterilecek her şey: adanın bir ya da iki hali (geçişteyse),
/// geçişin ilerlemesi ve altyazı.
struct PromoShot {
    let from: IslandViewModel
    let to: IslandViewModel?
    /// 0…1; `to` yoksa kullanılmaz.
    let progress: Double
    let caption: PromoCaption?
    let captionProgress: Double
    /// Sondaki fiyat kartı (0…1 görünürlük).
    let endCard: Double
    let glow: Color
    /// Kurulum sahneleri: ada yerine DMG penceresi ya da karşılama ekranı.
    var install: InstallStage? = nil
}

enum InstallStage {
    /// DMG penceresi; 0…1 sürükleme ilerlemesi.
    case dmg(Double)
    /// Karşılama ekranının adımı ve sahnenin görünürlüğü (0…1).
    case onboarding(step: Int, visible: Double)
    /// Son kart öncesi boş zemin.
    case blank
}

struct PromoCaption: Equatable {
    let title: String
    let subtitle: String
}

/// Videonun sahneleri. Her sahne kendi modellerini bir kez kurar, kare başına
/// yalnızca değişen değerleri (ilerleme, pil, akan yanıt) günceller.
@MainActor
private final class Story {
    let turkish: Bool
    private let prefs = Preferences.shared
    private let geometry = NotchGeometry(screenFrame: CGRect(origin: .zero, size: Design.windowSize), hasNotch: true,
                                         notchSize: CGSize(width: 185, height: 32))
    private let track: Track
    private let artwork = PreviewRenderer.sampleArtwork(hues: (0.95, 0.07))

    // Haller
    private lazy var closed = make()
    private lazy var compact = make(playing: true)
    private lazy var music = make(playing: true, expanded: true, tab: .music)
    private lazy var airPods = make(playing: true)
    private lazy var airDrop = make()
    private lazy var assistant = make(expanded: true, tab: .assistant)
    private lazy var calendar = make(expanded: true, tab: .calendar)
    private lazy var timer = make(expanded: true, tab: .timer)
    private lazy var shelf = make(expanded: true, tab: .shelf)
    private lazy var history = make(expanded: true, tab: .history)
    private lazy var endCompact = make(playing: true)

    private let musicGlow = Color(red: 0.95, green: 0.30, blue: 0.40)
    private let airPodsGlow = Color(red: 0.25, green: 0.85, blue: 0.45)
    private let airDropGlow = Color(red: 0.25, green: 0.55, blue: 1.0)

    init(turkish: Bool) {
        self.turkish = turkish
        track = Track(id: "promo", title: turkish ? "Gece Yarısı Sürüşü" : "Midnight Drive", artist: "Deniz & The Islands",
                      album: turkish ? "Neon Kıyılar" : "Neon Shores", duration: 214, artworkURL: nil)
    }

    /// Sahneler: (başlangıç, bitiş) saniye.
    private let intro = 0.0..<3.0
    private let musicScene = 3.0..<8.0
    private let airPodsScene = 8.0..<12.5
    private let airDropScene = 12.5..<18.0
    private let assistantScene = 18.0..<24.5
    private let tabsScene = 24.5..<28.5
    private let dmgScene = 28.5..<33.5
    private let permissionsScene = 33.5..<38.5
    private let outro = 38.5..<43.5
    var duration: Double { outro.upperBound }

    private func caption(_ tr: (String, String), _ en: (String, String)) -> PromoCaption {
        let pick = turkish ? tr : en
        return PromoCaption(title: pick.0, subtitle: pick.1)
    }

    func frame(at t: Double) -> PromoShot {
        switch t {
        case intro:
            let local = t - intro.lowerBound
            // Çentik bir an durur, sonra müzik kulakları açılır.
            let p = Ease.progress(local, start: 1.6, length: 0.7)
            return shot(closed, to: compact, p, caption: caption(("Mac'inde bir çentik var.", "Ona hayat ver."),
                                                                 ("Your Mac has a notch.", "Bring it to life.")),
                        captionAt: local, glow: musicGlow)

        case musicScene:
            let local = t - musicScene.lowerBound
            updatePlayer(music, position: 83 + local)
            let rings = Ease.progress(local, start: 1.0, length: 1.0)
            music.activities.forcePreviewHeadphones(HeadphoneStatus(name: "AirPods Pro", kind: .airPodsPro, battery: HeadphoneBatteryLevels(
                left: Int(82 * rings), right: Int(79 * rings), caseLevel: Int(64 * rings), single: nil)))
            if local < 0.8 {
                updatePlayer(compact, position: 83 + local)
                return shot(compact, to: music, Ease.progress(local, start: 0, length: 0.75),
                            caption: musicCaption, captionAt: local, glow: musicGlow)
            }
            return shot(music, caption: musicCaption, captionAt: local, glow: musicGlow)

        case airPodsScene:
            let local = t - airPodsScene.lowerBound
            let fill = Ease.smooth(Ease.progress(local, start: 0.8, length: 1.4))
            airPods.activities.forcePreview(.headphones(name: turkish ? "Deniz'in AirPods Pro'su" : "Deniz's AirPods Pro", kind: .airPodsPro, connected: true,
                                                        battery: local < 0.6 ? nil : HeadphoneBatteryLevels(
                                                            left: max(1, Int(72 * fill)), right: max(1, Int(68 * fill)),
                                                            caseLevel: max(1, Int(45 * fill)), single: nil)))
            let cap = caption(("AirPods takınca", "Sol, sağ ve kutu şarjı tek bakışta."),
                              ("Put in your AirPods", "Left, right and case battery at a glance."))
            if local < 0.7 {
                return shot(music, to: airPods, Ease.progress(local, start: 0, length: 0.65), caption: cap, captionAt: local, glow: airPodsGlow)
            }
            return shot(airPods, caption: cap, captionAt: local, glow: airPodsGlow)

        case airDropScene:
            let local = t - airDropScene.lowerBound
            let cap = caption(("AirDrop geldiğinde", "İniyor, indi, aç. Hepsi adada."),
                              ("When AirDrop arrives", "Receiving, done, open. All in the island."))
            let files = [URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")]
            let previous = airPods
            if local < 2.4 {
                let fraction = Ease.smooth(Ease.progress(local, start: 0.4, length: 1.9))
                airDrop.activities.forcePreview(.airDrop(AirDropTransfer(files: [], fraction: max(0.03, fraction), phase: .receiving)))
                if local < 0.6 {
                    return shot(previous, to: airDrop, Ease.progress(local, start: 0, length: 0.55), caption: cap, captionAt: local, glow: airDropGlow)
                }
                return shot(airDrop, caption: cap, captionAt: local, glow: airDropGlow)
            }
            if local < 3.2 {
                airDrop.activities.forcePreview(.airDrop(AirDropTransfer(files: files, fraction: 1, phase: .done)))
                return shot(airDrop, caption: cap, captionAt: local, glow: airDropGlow)
            }
            // "İndi" → aynı genişlikte aşağı uzar.
            airDrop.activities.forcePreview(.airDrop(AirDropTransfer(files: files, fraction: 1, phase: .done)))
            return shot(airDrop, to: airDropExpanded, Ease.progress(local, start: 3.2, length: 0.6), caption: cap, captionAt: local, glow: airDropGlow)

        case assistantScene:
            let local = t - assistantScene.lowerBound
            let question = turkish ? "Hafta sonu İstanbul'da hava nasıl olacak?" : "What's a good 20-minute dinner idea?"
            let answer = turkish
                ? "Cumartesi **güneşli ve 19°C**, pazar öğleden sonra hafif yağmur bekleniyor. Dışarı çıkacaksan cumartesiyi seç; pazar için yanına bir yağmurluk al."
                : "Try a **garlic-lemon shrimp pasta**: boil the pasta, sauté shrimp with garlic and chili, then toss with lemon, butter and parsley. Ready in about 20 minutes."
            let typed = Ease.progress(local, start: 0.9, length: 0.9)
            let streamed = Ease.progress(local, start: 2.2, length: 2.6)
            if local < 2.2 {
                let shown = String(question.prefix(Int(Double(question.count) * typed)))
                assistant.features.assistant.applyPreview(turns: [])
                assistant.features.assistant.draft = shown
            } else {
                assistant.features.assistant.draft = ""
                let partial = String(answer.prefix(Int(Double(answer.count) * streamed)))
                assistant.features.assistant.applyPreview(turns: [(question, partial)], status: streamed < 1 ? .answering : .idle)
            }
            let cap = caption(("Yapay zekaya sor", "Claude, ChatGPT, Gemini ya da Grok. Yazarak veya sesle."),
                              ("Ask AI from the notch", "Claude, ChatGPT, Gemini or Grok. Type or talk."))
            if local < 0.75 {
                return shot(airDropExpanded, to: assistant, Ease.progress(local, start: 0, length: 0.7), caption: cap, captionAt: local, glow: assistantGlow)
            }
            return shot(assistant, caption: cap, captionAt: local, glow: assistantGlow)

        case tabsScene:
            let local = t - tabsScene.lowerBound
            let cap = caption(("Ve dahası", "Takvim, zamanlayıcı, dosya rafı, pano geçmişi…"),
                              ("And so much more", "Calendar, timer, file shelf, clipboard history…"))
            let pages = [assistant, calendar, timer, shelf, history]
            let step = 0.95
            let index = min(Int(local / step), pages.count - 2)
            let p = Ease.progress(local - Double(index) * step, start: 0.55, length: 0.4)
            return shot(pages[index], to: pages[index + 1], p, caption: cap, captionAt: local, glow: .purple)

        case dmgScene:
            let local = t - dmgScene.lowerBound
            let cap = caption(("Kurulum bir dakika", "DMG'yi aç, Beacon'ı Uygulamalar'a sürükle. Apple onaylı, uyarı çıkmaz."),
                              ("Installs in a minute", "Open the DMG and drag Beacon to Applications. Notarized by Apple."))
            var shot = shot(closed, caption: cap, captionAt: local, glow: airDropGlow)
            shot.install = .dmg(Ease.progress(local, start: 1.0, length: 1.8))
            return shot

        case permissionsScene:
            let local = t - permissionsScene.lowerBound
            let cap = caption(("İzinler senin elinde", "Her izin ne işe yaradığıyla anlatılır. Hepsi isteğe bağlı."),
                              ("You stay in control", "Every permission is explained. All of them are optional."))
            var shot = shot(closed, caption: cap, captionAt: local, glow: Color(red: 0.3, green: 0.8, blue: 0.6))
            shot.install = .onboarding(step: local < 1.8 ? 0 : 1, visible: 1)
            return shot

        default:
            let local = t - outro.lowerBound
            let card = Ease.smooth(Ease.progress(local, start: 0, length: 0.8))
            var shot = PromoShot(from: closed, to: nil, progress: 0, caption: nil, captionProgress: 0,
                                 endCard: card, glow: musicGlow)
            shot.install = .blank
            return shot
        }
    }

    private var musicCaption: PromoCaption {
        caption(("Müzik, çentiğin içinde", "Kapak, ilerleme, kontroller ve kulaklık şarjı."),
                ("Music, right in the notch", "Artwork, progress, controls and headphone battery."))
    }

    private var assistantGlow: Color { Color(red: 0.85, green: 0.47, blue: 0.34) }

    private lazy var airDropExpanded: IslandViewModel = {
        let model = make()
        model.activities.forcePreview(.airDrop(AirDropTransfer(files: [URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")],
                                                               fraction: 1, phase: .expanded)))
        return model
    }()

    private func shot(_ from: IslandViewModel, to: IslandViewModel? = nil, _ progress: Double = 0,
                      caption: PromoCaption?, captionAt local: Double, glow: Color) -> PromoShot {
        PromoShot(from: from, to: to, progress: progress, caption: caption,
                  captionProgress: Ease.smooth(Ease.progress(local, start: 0.1, length: 0.5)), endCard: 0, glow: glow)
    }

    private func updatePlayer(_ model: IslandViewModel, position: Double) {
        model.player.applyPreview(source: .spotify, track: track, playing: true, position: position, artwork: artwork)
    }

    private func make(playing: Bool = false, expanded: Bool = false, tab: IslandTab = .music) -> IslandViewModel {
        let player = NowPlayingService(prefs: prefs)
        if playing || tab == .music && expanded {
            player.applyPreview(source: .spotify, track: track, playing: true, position: 83, artwork: artwork)
        }
        let features = Features(prefs: prefs)
        let now = Date()
        switch tab {
        case .calendar:
            features.calendar.applyPreview(events: [
                CalendarEvent(id: "1", title: turkish ? "Tasarım incelemesi" : "Design review", start: now.addingTimeInterval(-600),
                              end: now.addingTimeInterval(1800), isAllDay: false, color: .orange, meetingLink: URL(string: "https://zoom.us/j/1")),
                CalendarEvent(id: "2", title: turkish ? "Haftalık plan" : "Weekly planning", start: now.addingTimeInterval(2400),
                              end: now.addingTimeInterval(4200), isAllDay: false, color: .blue, meetingLink: URL(string: "https://meet.google.com/a")),
                CalendarEvent(id: "3", title: turkish ? "Spor salonu" : "Gym", start: now.addingTimeInterval(9000),
                              end: now.addingTimeInterval(12600), isAllDay: false, color: .green, meetingLink: nil),
            ], eventDays: [3, 9, 14, 21, 28])
        case .timer:
            features.pomodoro.applyPreview(mode: .work, phase: .running, remaining: 17 * 60 + 42)
        case .shelf:
            features.shelf.add([URL(fileURLWithPath: "/System/Applications/Calculator.app"),
                                URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
                                URL(fileURLWithPath: "/etc/hosts")])
        case .history:
            let notes = ImageTools.rasterize(NSWorkspace.shared.icon(forFile: "/System/Applications/Notes.app"), side: 14)
            let safari = ImageTools.rasterize(NSWorkspace.shared.icon(forFile: "/Applications/Safari.app"), side: 14)
            features.clipboard.applyPreview([
                ClipboardItem(content: .text(turkish ? "Cuma 19:00, Kadıköy'de buluşuyoruz" : "Dinner Friday 7pm, see you there"),
                              date: now.addingTimeInterval(-20), appName: turkish ? "Mesajlar" : "Messages", appBundleID: nil, appIcon: notes),
                ClipboardItem(content: .image(PreviewRenderer.sampleArtwork(hues: (0.6, 0.8))),
                              date: now.addingTimeInterval(-300), appName: nil, appBundleID: nil, appIcon: nil),
                ClipboardItem(content: .text("https://apple.com/macbook-pro"), date: now.addingTimeInterval(-900),
                              appName: "Safari", appBundleID: nil, appIcon: safari, pinned: true),
            ])
        case .assistant:
            features.assistant.applyPreview(turns: [])
        default:
            break
        }
        let model = IslandViewModel(geometry: geometry, player: player, activities: ActivityCenter(prefs: prefs), prefs: prefs, features: features)
        model.forcePreview(expanded: expanded, tab: tab)
        return model
    }
}

// MARK: - Zamanlama

enum Ease {
    /// `start` anından itibaren `length` sürede 0'dan 1'e.
    static func progress(_ t: Double, start: Double, length: Double) -> Double {
        min(max((t - start) / length, 0), 1)
    }

    static func smooth(_ p: Double) -> Double { p * p * (3 - 2 * p) }

    /// Adanın kendi yay animasyonuna benzer: hızlı başlar, hafifçe taşıp oturur.
    static func spring(_ p: Double) -> Double {
        guard p > 0 else { return 0 }
        guard p < 1 else { return 1 }
        return 1 - exp(-7 * p) * cos(p * .pi * 1.6) * (1 - p)
    }
}

// MARK: - Kare

private struct PromoFrame: View {
    let frame: PromoShot
    let format: PromoRenderer.Format
    let turkish: Bool

    var body: some View {
        ZStack {
            background
            if format == .vertical {
                VStack(spacing: 0) {
                    brand.padding(.top, 120)
                    captionView
                        .frame(height: 150, alignment: .top)
                        .padding(.top, 64)
                        .padding(.horizontal, 24)
                    stage(width: 516, height: 330)
                        .padding(.top, 14)
                    Spacer(minLength: 0)
                }
            } else {
                HStack(spacing: 28) {
                    VStack(alignment: .leading, spacing: 26) {
                        brand
                        captionView.frame(height: 150, alignment: .top)
                    }
                    .frame(width: 330, alignment: .leading)
                    stage(width: 540, height: 330)
                }
                .padding(.horizontal, 36)
            }
            endCard
        }
        .clipped()
    }

    private var background: some View {
        ZStack {
            Color(red: 0.035, green: 0.035, blue: 0.05)
            RadialGradient(colors: [frame.glow.opacity(0.35), .clear], center: format == .vertical ? UnitPoint(x: 0.5, y: 0.55) : UnitPoint(x: 0.7, y: 0.45),
                           startRadius: 10, endRadius: format == .vertical ? 420 : 460)
        }
    }

    private var brand: some View {
        HStack(spacing: 10) {
            if let icon = PromoAssets.icon {
                Image(nsImage: icon).resizable().frame(width: 34, height: 34)
            }
            Text("Beacon")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .opacity(1 - frame.endCard)
    }

    @ViewBuilder
    private var captionView: some View {
        if let caption = frame.caption {
            let p = frame.captionProgress
            VStack(alignment: format == .vertical ? .center : .leading, spacing: 12) {
                Text(caption.title)
                    .font(.system(size: format == .vertical ? 38 : 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(caption.subtitle)
                    .font(.system(size: format == .vertical ? 19 : 18, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
            }
            .multilineTextAlignment(format == .vertical ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(p)
            .offset(y: (1 - p) * 14)
            .id(caption.title)
        }
    }

    @ViewBuilder
    private func stage(width: CGFloat, height: CGFloat) -> some View {
        switch frame.install {
        case nil:
            screen(width: width, height: height)
        case .dmg(let progress):
            PromoDMGWindow(progress: progress, turkish: turkish)
                .frame(width: width, height: height)
        case .onboarding(let step, _):
            PromoOnboarding(step: step)
                .frame(width: width, height: height)
        case .blank:
            Color.clear.frame(width: width, height: height)
        }
    }

    /// Mac ekranının üst kısmı: duvar kağıdı, menü çubuğu, çentik ve ada.
    /// Kamera adayı izler: ada küçükken yaklaşır, açılınca uzaklaşır.
    private func screen(width: CGFloat, height: CGFloat) -> some View {
        let window = Design.windowSize
        let islandWidth = PromoIsland.outerWidth(frame)
        let scale = min(max(width * 0.94 / islandWidth, 0.7), 1.55)
        let canvas = CGSize(width: width / scale, height: height / scale)
        return ZStack(alignment: .top) {
            // Menü çubuğu her zaman tam ekran genişliğinde dizilir; yakınlaşınca kenarları dışarıda kalır.
            PromoDesktop(notch: frame.from.geometry.notchSize, turkish: turkish)
                .frame(width: max(canvas.width, window.width), height: canvas.height)
            PromoIsland(frame: frame)
                .frame(width: window.width, height: window.height, alignment: .top)
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .top)
        .scaleEffect(scale, anchor: .top)
        .frame(width: width, height: height, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .scaleEffect(1 - frame.endCard * 0.06)
        .opacity(1 - frame.endCard)
    }

    @ViewBuilder
    private var endCard: some View {
        if frame.endCard > 0 {
            let p = frame.endCard
            VStack(spacing: 18) {
                if let icon = PromoAssets.icon {
                    Image(nsImage: icon).resizable().frame(width: 120, height: 120)
                        .shadow(color: frame.glow.opacity(0.5), radius: 30)
                }
                Text("Beacon")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(turkish ? "Mac'in için canlı ada" : "A living island for your Mac's notch")
                    .font(.system(size: 21, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                Text(turkish ? "Ücretsiz · Açık kaynak" : "Free · Open source")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.white))
                    .padding(.top, 8)
                Text(turkish ? "macOS 14 ve sonrası · github.com/DenizGoksu/beacon" : "macOS 14 or later · github.com/DenizGoksu/beacon")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.55 * p))
            .opacity(p)
            .scaleEffect(0.94 + 0.06 * p)
        }
    }
}

private enum PromoAssets {
    @MainActor static let icon: NSImage? = {
        let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/icon-1024.png")
        return NSImage(contentsOf: url)
    }()
}

private struct PromoDesktop: View {
    let notch: CGSize
    let turkish: Bool

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.13, green: 0.16, blue: 0.38), Color(red: 0.42, green: 0.27, blue: 0.55),
                                    Color(red: 0.88, green: 0.52, blue: 0.42)],
                           startPoint: .top, endPoint: .bottom)
            HStack(spacing: 16) {
                Image(systemName: "applelogo").font(.system(size: 13, weight: .semibold))
                Text("Finder").fontWeight(.bold)
                Text(turkish ? "Dosya" : "File")
                Text(turkish ? "Düzen" : "Edit")
                Text(turkish ? "Görüntü" : "View")
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text(turkish ? "Cmt 14:32" : "Sat 2:32 PM")
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 14)
            .frame(height: notch.height)
            .background(.black.opacity(0.18))
        }
    }
}

/// Beacon; geçişteyse iki hal arasında şekil büyür/küçülür, içerik çapraz geçer.
private struct PromoIsland: View {
    let frame: PromoShot

    /// Adanın o anki dış genişliği (üst kıvrımlar dahil); kamera buna göre yaklaşır.
    /// Kamera adanın yayını izler (taşma kısmı hariç, sallanmasın).
    static func outerWidth(_ frame: PromoShot) -> CGFloat {
        func width(_ model: IslandViewModel) -> CGFloat {
            model.bodySize(for: model.state).width
        }
        guard let to = frame.to else { return width(frame.from) }
        let p = min(Ease.spring(frame.progress), 1)
        return width(frame.from) + (width(to) - width(frame.from)) * CGFloat(p)
    }

    var body: some View {
        let from = frame.from
        if let to = frame.to {
            let p = frame.progress
            let s = Ease.spring(p)
            let a = from.bodySize(for: from.state), b = to.bodySize(for: to.state)
            let ca = from.corners, cb = to.corners
            let size = CGSize(width: lerp(a.width, b.width, s), height: max(lerp(a.height, b.height, s), 1))
            let top = lerp(ca.top, cb.top, min(s, 1)), bottom = lerp(ca.bottom, cb.bottom, min(s, 1))
            let shape = IslandShape(topRadius: top, bottomRadius: bottom)
            let elevated = size.height > from.geometry.notchSize.height + 8
            ZStack(alignment: .top) {
                // Gölge
                shape.fill(.black)
                    .frame(width: size.width + top * 2, height: size.height)
                    .blur(radius: 18).opacity(elevated ? 0.45 : 0).offset(y: 10)
                ZStack(alignment: .top) {
                    shape.fill(.black)
                        .frame(width: size.width + top * 2, height: size.height)
                    // Yeni hal eskisinin üstüne hızla belirir; ikisi birlikte soluklaşıp kararmaz.
                    island(from)
                        .opacity(1 - Ease.smooth(Ease.progress(p, start: 0.15, length: 0.35)))
                    island(to)
                        .scaleEffect(0.95 + 0.05 * Ease.smooth(Ease.progress(p, start: 0.05, length: 0.7)), anchor: .top)
                        .blur(radius: (1 - Ease.progress(p, start: 0.05, length: 0.4)) * 2)
                        .opacity(Ease.smooth(Ease.progress(p, start: 0.05, length: 0.4)))
                }
                .frame(width: Design.windowSize.width, height: Design.windowSize.height, alignment: .top)
                .mask(alignment: .top) {
                    shape.frame(width: size.width + top * 2, height: size.height)
                }
            }
            .frame(width: Design.windowSize.width, height: Design.windowSize.height, alignment: .top)
        } else {
            island(from)
        }
    }

    private func island(_ model: IslandViewModel) -> some View {
        IslandView(model: model, player: model.player, activities: model.activities, prefs: Preferences.shared)
            .frame(width: Design.windowSize.width, height: Design.windowSize.height, alignment: .top)
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }
}

// MARK: - Kurulum sahneleri

/// DMG penceresi: Beacon simgesi imleçle Uygulamalar klasörüne sürüklenir.
private struct PromoDMGWindow: View {
    let progress: Double
    let turkish: Bool

    @MainActor private static let folderIcon: NSImage = {
        let icon = NSWorkspace.shared.icon(forFile: "/Applications")
        icon.size = NSSize(width: 256, height: 256)
        return icon
    }()

    var body: some View {
        let p = Ease.smooth(progress)
        let done = progress >= 1
        VStack(spacing: 0) {
            // Başlık çubuğu
            ZStack {
                HStack(spacing: 7) {
                    ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18),
                             Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) { color in
                        Circle().fill(color).frame(width: 11, height: 11)
                    }
                    Spacer()
                }
                Text("Beacon 0.7.0").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Color(white: 0.17))

            GeometryReader { geo in
                let left = CGPoint(x: geo.size.width * 0.27, y: geo.size.height * 0.46)
                let right = CGPoint(x: geo.size.width * 0.73, y: geo.size.height * 0.46)
                let dragging = progress > 0 && !done
                let position = CGPoint(x: left.x + (right.x - left.x) * p, y: left.y - sin(p * .pi) * 26)
                ZStack {
                    Color(white: 0.11)
                    // Ok
                    Image(systemName: "arrow.right")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white.opacity(0.25))
                        .position(x: geo.size.width / 2, y: left.y)
                    // Uygulamalar klasörü
                    VStack(spacing: 8) {
                        Image(nsImage: Self.folderIcon)
                            .resizable().frame(width: 96, height: 96)
                            .scaleEffect(p > 0.85 && !done ? 1.08 : 1)
                        Text(turkish ? "Uygulamalar" : "Applications").font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(p > 0.85 && !done ? 0.14 : 0)))
                    .position(right)
                    // Yerinde kalan soluk Beacon (sürüklerken)
                    appLabel.opacity(dragging ? 0.35 : (done ? 0.35 : 1)).position(left)
                    if dragging {
                        PromoAppIcon(size: 96).opacity(0.85).position(position)
                        Image(systemName: "cursorarrow").font(.system(size: 22)).foregroundStyle(.white)
                            .shadow(radius: 2).position(x: position.x + 30, y: position.y + 34)
                    }
                    if done {
                        Label(turkish ? "Beacon Uygulamalar'a kopyalandı" : "Beacon copied to Applications",
                              systemImage: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Design.charging)
                            .position(x: geo.size.width / 2, y: geo.size.height - 34)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .padding(.horizontal, 30)
        .padding(.vertical, 10)
    }

    private var appLabel: some View {
        VStack(spacing: 8) {
            PromoAppIcon(size: 96)
            Text("Beacon").font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
        }
    }
}

private struct PromoAppIcon: View {
    let size: CGFloat
    var body: some View {
        if let icon = PromoAssets.icon {
            Image(nsImage: icon).resizable().frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.22).fill(.black).frame(width: size, height: size)
        }
    }
}

/// Uygulamadaki gerçek karşılama ekranı, pencere içinde.
private struct PromoOnboarding: View {
    let step: Int
    @MainActor private static let calendar = Features(prefs: .shared).calendar

    var body: some View {
        let prefs = Preferences.shared
        GeometryReader { geo in
            let scale = min(geo.size.height / 470, geo.size.width / 520)
            OnboardingView(prefs: prefs, calendar: Self.calendar, initialStep: step) {}
                .background(Color(white: 0.16))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
                .id(step)
        }
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
    }
}

// MARK: - MP4 yazıcı

private final class VideoWriter {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let size: CGSize
    private let fps: Int32

    init?(url: URL, size: CGSize, fps: Int) {
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 14_000_000,
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ]
        input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)
        self.writer = writer
        self.size = size
        self.fps = Int32(fps)
    }

    func append(_ image: CGImage, at index: Int) {
        while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
        guard let pool = adaptor.pixelBufferPool else { return }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        if let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                                   bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
            context.setFillColor(.black)
            context.fill(CGRect(origin: .zero, size: size))
            context.draw(image, in: CGRect(origin: .zero, size: size))
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: fps))
    }

    func finish() {
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        while done.wait(timeout: .now() + 0.01) == .timedOut {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
    }
}
