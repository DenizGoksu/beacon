import AppKit
import Combine
import Sparkle

/// Sparkle ile otomatik güncellemeler.
///
/// Güvenlik notları:
/// - Güncelleme listesi (appcast) ve dosyalar yalnızca HTTPS ile indirilir.
/// - Her güncelleme, Info.plist'teki `SUPublicEDKey` ile eşleşen gizli anahtarla
///   imzalanmış olmalıdır; imzası tutmayan dosya kurulmaz. Gizli anahtar yalnızca
///   geliştiricinin Anahtar Zinciri'nde ve GitHub'daki gizli değerdedir.
/// - Kontrol sırasında sistem bilgisi gönderilmez (`SUEnableSystemProfiling` kapalı).
/// - Kum havuzundaki uygulama güncellemeyi Sparkle'ın kendi yükleyici servisiyle
///   kurar (`SUEnableInstallerLauncherService`).
final class AppUpdater: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    static let shared = AppUpdater()

    /// O an bir kontrol yapılabilir mi (ör. süren bir kontrol yoksa).
    @Published private(set) var canCheck = false
    @Published var automaticallyChecks = false {
        didSet {
            guard isRunning, controller.updater.automaticallyChecksForUpdates != automaticallyChecks else { return }
            controller.updater.automaticallyChecksForUpdates = automaticallyChecks
        }
    }

    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
    private var isRunning = false

    /// Yalnızca paketlenmiş uygulamada başlar; `swift run` ya da önizleme çizimlerinde başlamaz.
    func start() {
        guard !isRunning, Bundle.main.bundleURL.pathExtension == "app" else { return }
        controller.startUpdater()
        isRunning = true
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
        controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .assign(to: &$canCheck)
    }

    func checkForUpdates() {
        guard isRunning else { return }
        // Menü çubuğu uygulamasında pencere öne gelsin diye.
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUStandardUserDriverDelegate

    /// Beacon menü çubuğunda yaşadığı için zamanlanmış kontrolde bulunan güncelleme,
    /// kullanıcının o anki işini bölmeden gösterilir.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        // Güncelleme penceresi diğer pencerelerin arkasında kalmasın.
        if handleShowingUpdate { NSApp.activate() }
    }
}
