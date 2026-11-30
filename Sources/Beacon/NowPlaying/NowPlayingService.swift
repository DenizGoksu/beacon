import AppKit
import Combine
import SwiftUI

/// Çalan şarkıyı izler ve müzik uygulamalarına komut gönderir.
///
/// Apple Events çağrıları ana iş parçacığını bekletmesin diye seri bir arka plan
/// kuyruğunda yapılır; sonuçlar ana aktöre taşınır. Uygulamalar çalma durumunu
/// değiştirince yayınladıkları bildirimle hemen, ayrıca ara ara yoklanarak güncellenir.
final class NowPlayingService: ObservableObject {
    @Published private(set) var source: PlayerSource?
    @Published private(set) var track: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var artwork: NSImage?
    @Published private(set) var accent: Color = Design.fallbackAccent
    @Published private(set) var access: [PlayerSource: AutomationAccess] = [:]

    /// Son okunan konum ve okunduğu an; arada geçen süre tahmin edilir.
    private var position: Double = 0
    private var positionDate = Date()

    private let prefs: Preferences
    private let bridges: [PlayerSource: AppleScriptBridge]
    private let scriptQueue = DispatchQueue(label: "dev.denizgoksu.Beacon.applescript", qos: .userInitiated)
    private var pollInFlight = false
    private var pollPending = false
    private let artworkLoader = ArtworkLoader()
    private var artworkTask: Task<Void, Never>?
    private var artworkTrackID: String?
    /// En son çalan uygulama; ikisi birden duraklatılmışsa bu gösterilir.
    private var lastActiveSource: PlayerSource?
    private var timer: Timer?
    private var observers: [any NSObjectProtocol] = []
    private var cancellables: Set<AnyCancellable> = []
    private var isPreview = false

    init(prefs: Preferences) {
        self.prefs = prefs
        var bridges: [PlayerSource: AppleScriptBridge] = [:]
        for source in PlayerSource.allCases { bridges[source] = AppleScriptBridge(source: source) }
        self.bridges = bridges
    }

    var hasTrack: Bool { track != nil }

    /// Şarkının şu anki konumu (saniye).
    func position(at date: Date) -> Double {
        guard let track else { return 0 }
        let elapsed = isPlaying ? date.timeIntervalSince(positionDate) : 0
        let value = position + elapsed
        return track.duration > 0 ? min(max(0, value), track.duration) : max(0, value)
    }

    // MARK: Yaşam döngüsü

    func start() {
        guard timer == nil, !isPreview else { return }
        let center = DistributedNotificationCenter.default()
        for source in PlayerSource.allCases {
            observers.append(center.addObserver(forName: source.playbackNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            })
        }
        // Uygulama açılıp kapanınca hemen güncelle.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            })
        }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        prefs.$spotifyEnabled.combineLatest(prefs.$appleMusicEnabled)
            .dropFirst()
            .sink { [weak self] _, _ in DispatchQueue.main.async { self?.poll() } }
            .store(in: &cancellables)
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        let center = DistributedNotificationCenter.default()
        for observer in observers {
            center.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observers.removeAll()
        cancellables.removeAll()
        artworkTask?.cancel()
    }

    // MARK: Okuma

    private func enabled(_ source: PlayerSource) -> Bool {
        switch source {
        case .spotify: return prefs.spotifyEnabled
        case .appleMusic: return prefs.appleMusicEnabled
        }
    }

    func poll() {
        guard !isPreview else { return }
        // Süren bir okuma varsa bitince bir kez daha okunur; çağrılar yığılmaz.
        guard !pollInFlight else { pollPending = true; return }
        pollInFlight = true
        let targets = PlayerSource.allCases.filter(enabled).compactMap { bridges[$0] }
        scriptQueue.async { [weak self] in
            var snapshots: [PlayerSnapshot] = []
            var access: [PlayerSource: AutomationAccess] = [:]
            for bridge in targets {
                if let snapshot = bridge.snapshot() { snapshots.append(snapshot) }
                access[bridge.source] = bridge.access
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.update(snapshots: snapshots, access: access)
                self.pollInFlight = false
                if self.pollPending {
                    self.pollPending = false
                    self.poll()
                }
            }
        }
    }

    private func update(snapshots: [PlayerSnapshot], access: [PlayerSource: AutomationAccess]) {
        if self.access != access { self.access = access }
        // Önce çalan, yoksa en son çalanın duraklatılmış hali, yoksa herhangi biri.
        let active = snapshots.first { $0.state == .playing }
            ?? snapshots.first { $0.source == lastActiveSource && $0.state == .paused }
            ?? snapshots.first { $0.state == .paused }
        apply(active)
    }

    private func apply(_ snapshot: PlayerSnapshot?) {
        guard let snapshot, let newTrack = snapshot.track, snapshot.state != .stopped else {
            if track != nil || source != nil {
                source = nil
                track = nil
                isPlaying = false
                setArtwork(nil)
                artworkTrackID = nil
            }
            return
        }
        if snapshot.state == .playing { lastActiveSource = snapshot.source }
        if source != snapshot.source { source = snapshot.source }
        let playing = snapshot.state == .playing
        if isPlaying != playing { isPlaying = playing }
        position = snapshot.position
        positionDate = Date()
        if track != newTrack {
            track = newTrack
            loadArtwork(for: newTrack, source: snapshot.source)
        }
    }

    private func loadArtwork(for track: Track, source: PlayerSource) {
        guard artworkTrackID != track.id else { return }
        artworkTrackID = track.id
        artworkTask?.cancel()
        let id = track.id
        if let url = track.artworkURL {
            artworkTask = Task { [weak self, artworkLoader] in
                let image = await artworkLoader.image(for: url, key: id)
                guard !Task.isCancelled, let self, self.artworkTrackID == id else { return }
                self.setArtwork(image)
            }
        } else if source == .appleMusic, let bridge = bridges[source] {
            scriptQueue.async { [weak self] in
                let data = bridge.artworkData()
                let image = data.flatMap { ImageTools.thumbnail(data: $0, maxPixels: 600) }
                DispatchQueue.main.async {
                    guard let self, self.artworkTrackID == id else { return }
                    self.setArtwork(image)
                }
            }
        } else {
            setArtwork(nil)
        }
    }

    private func setArtwork(_ image: NSImage?) {
        artwork = image
        let extracted = image.flatMap(ColorExtractor.accent(from:)).map { Color(nsColor: $0) }
        withAnimation(Design.content) { accent = extracted ?? Design.fallbackAccent }
    }

    // MARK: Komutlar

    func send(_ command: PlayerCommand) {
        guard let source, let bridge = bridges[source] else { return }
        // Arayüz hemen tepki versin; gerçek durum bir sonraki okumada gelir.
        switch command {
        case .playPause:
            position = position(at: Date())
            positionDate = Date()
            isPlaying.toggle()
        case .seek(let seconds):
            position = max(0, seconds)
            positionDate = Date()
        case .next, .previous:
            break
        }
        scriptQueue.async { [weak self] in
            bridge.send(command)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self?.poll() }
        }
    }

    /// İzin reddedildikten sonra kullanıcı Sistem Ayarları'nda açınca tekrar dener.
    func retryAccess() { poll() }

    // MARK: Önizleme

    /// Ekran görüntüleri ve ayarlardaki canlı önizleme için sahte durum.
    func applyPreview(source: PlayerSource, track: Track?, playing: Bool, position: Double, artwork: NSImage?) {
        isPreview = true
        self.source = track == nil ? nil : source
        self.track = track
        isPlaying = playing
        self.position = position
        positionDate = Date()
        self.artwork = artwork
        accent = artwork.flatMap(ColorExtractor.accent(from:)).map { Color(nsColor: $0) } ?? Design.fallbackAccent
    }
}
