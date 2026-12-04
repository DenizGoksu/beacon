import SwiftUI

/// İlk açılışta: Beacon'ı tanıtır ve izinleri tek tek, ne işe yaradığını
/// söyleyerek ister. Hiçbir izin zorunlu değildir; atlanabilir.
struct OnboardingView: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var calendar: CalendarService
    let finish: () -> Void

    @State private var step: Int
    @State private var keyPermission = MediaKeyInterceptor.hasPermission

    /// `initialStep` yalnızca tanıtım videosunda izinler sayfasını çizmek için.
    init(prefs: Preferences, calendar: CalendarService, initialStep: Int = 0, finish: @escaping () -> Void) {
        self.prefs = prefs
        self.calendar = calendar
        self.finish = finish
        _step = State(initialValue: initialStep)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: welcome
                case 1: permissions
                default: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            footer
        }
        .padding(28)
        .frame(width: 520, height: 470)
        .environment(\.locale, prefs.locale)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: step)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            keyPermission = MediaKeyInterceptor.hasPermission
        }
    }

    // MARK: Adımlar

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 96, height: 96)
            Text(L.t("Beacon'a hoş geldin", "Welcome to Beacon"))
                .font(.system(size: 26, weight: .bold))
            Text(L.t("Çentiğin artık işe yarıyor: çalan müzik, ses ve parlaklık, şarj, AirDrop, takvim, zamanlayıcı, dosya rafı ve pano geçmişi. Fareyi çentiğe götürmen yeterli.",
                     "Your notch, put to work: now playing, volume and brightness, charging, AirDrop, calendar, timer, file shelf and clipboard history. Just move the pointer to the notch."))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            languagePicker
                .frame(width: 280)
                .padding(.top, 6)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L.t("İzinler", "Permissions"))
                .font(.system(size: 22, weight: .bold))
            Text(L.t("Hepsi isteğe bağlı. Beacon hiçbir veriyi bu Mac'ten dışarı göndermez.",
                     "All optional. Beacon never sends your data off this Mac."))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            PermissionRow(symbol: "music.note", title: L.t("Müzik", "Music"),
                          detail: L.t("Spotify ya da Müzik ilk çaldığında macOS izin sorar. Beacon yalnızca çalan şarkıyı okur ve kontrol eder.",
                                      "macOS asks the first time Spotify or Music plays. Beacon only reads and controls the current track."),
                          state: .info)
            PermissionRow(symbol: "speaker.wave.2.fill", title: L.t("Ses ve parlaklık tuşları", "Volume and brightness keys"),
                          detail: L.t("Sistem göstergesinin yerine adayı göstermek için Erişilebilirlik izni gerekir. Beacon yalnızca bu tuşlara bakar.",
                                      "Needed to show the island instead of the system indicator. Beacon only looks at these keys."),
                          state: keyPermission ? .granted : .action(L.t("İzin ver", "Allow")) {
                              MediaKeyInterceptor.requestPermission()
                              SystemSettings.open(.accessibility)
                          })
            PermissionRow(symbol: "calendar", title: L.t("Takvim", "Calendar"),
                          detail: L.t("Sıradaki toplantı ve \"Katıl\" düğmesi için. Yalnızca okunur.",
                                      "For your next meeting and the Join button. Read-only."),
                          state: calendarState)
            PermissionRow(symbol: "doc.on.clipboard", title: L.t("Pano geçmişi", "Clipboard history"),
                          detail: L.t("Varsayılan olarak kapalı. Açarsan yalnızca bellekte tutulur, şifre uygulamaları hariç.",
                                      "Off by default. If you turn it on, it lives only in memory and skips password managers."),
                          state: prefs.clipboardCapture ? .granted : .action(L.t("Aç", "Turn on")) {
                              prefs.historyEnabled = true
                              prefs.clipboardCapture = true
                          })
        }
    }

    @ViewBuilder
    private var languagePicker: some View {
        if PreviewRenderer.isRendering {
            // ImageRenderer AppKit denetimlerini çizemez; tanıtım videosu için taklidi.
            HStack(spacing: 2) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.title)
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 5).fill(language == prefs.language ? Color.white.opacity(0.22) : .clear))
                }
            }
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.08)))
        } else {
            Picker(L.t("Dil", "Language"), selection: $prefs.language) {
                ForEach(AppLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private var calendarState: PermissionRow.State {
        switch calendar.access {
        case .granted: return .granted
        case .notDetermined: return .action(L.t("İzin ver", "Allow")) { calendar.requestAccess() }
        case .denied: return .action(L.t("Ayarları aç", "Open Settings")) { SystemSettings.open(.calendars) }
        }
    }

    private var done: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54))
                .foregroundStyle(Design.charging)
            Text(L.t("Hazırsın", "You're all set"))
                .font(.system(size: 24, weight: .bold))
            VStack(alignment: .leading, spacing: 8) {
                tip("cursorarrow.motionlines", L.t("Fareyi çentiğe götür: ada açılır.", "Move the pointer to the notch to open the island."))
                tip("doc.on.doc", L.t("Dosyaları çentiğe sürükle: rafta bekler.", "Drag files onto the notch to shelve them."))
                if let combo = prefs.searchEnabled ? prefs.searchHotkey.title : nil {
                    tip("magnifyingglass", L.t("\(combo): arama", "\(combo): search"))
                }
                tip("capsule.fill", L.t("Ayarlar menü çubuğundaki Beacon simgesinde.", "Settings live in the Beacon menu bar icon."))
            }
            .padding(.top, 4)
        }
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.system(size: 13))
    }

    private var footer: some View {
        HStack {
            if step > 0 && step < 2 {
                RenderableButton(title: L.t("Geri", "Back"), large: true) { step -= 1 }
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<3) { index in
                    Circle().fill(index == step ? Color.primary : Color.secondary.opacity(0.4)).frame(width: 6, height: 6)
                }
            }
            Spacer()
            RenderableButton(title: step < 2 ? L.t("Devam", "Continue") : L.t("Başla", "Get started"), prominent: true, large: true) {
                if step < 2 { step += 1 } else { finish() }
            }
            .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
    }
}

private struct PermissionRow: View {
    enum State {
        case info
        case granted
        case action(String, () -> Void)
    }

    let symbol: String
    let title: String
    let detail: String
    let state: State

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.secondary.opacity(0.15)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            switch state {
            case .info:
                EmptyView()
            case .granted:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Design.charging).font(.system(size: 18))
            case .action(let label, let action):
                RenderableButton(title: label, action: action)
            }
        }
    }
}

/// Düğme; tanıtım videosu çizilirken (ImageRenderer AppKit düğmesini çizemez) SwiftUI taklidi.
struct RenderableButton: View {
    let title: String
    var prominent = false
    var large = false
    let action: () -> Void

    var body: some View {
        if PreviewRenderer.isRendering {
            Text(title)
                .font(.system(size: large ? 13 : 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, large ? 14 : 10)
                .padding(.vertical, large ? 6 : 3)
                .background(RoundedRectangle(cornerRadius: 6).fill(prominent ? Color.accentColor : Color.white.opacity(0.16)))
        } else {
            Button(title, action: action)
        }
    }
}
