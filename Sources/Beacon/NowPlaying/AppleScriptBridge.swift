import AppKit

/// Bir müzik uygulamasıyla Apple Events üzerinden konuşur.
///
/// Güvenlik: betikler sabittir ve derlenip önbelleğe alınır; dışarıdan gelen hiçbir
/// metin betiğe eklenmez (tek değişken, sayıya çevrilmiş konum). Uygulama çalışmıyorsa
/// hiç komut gönderilmez; çünkü `tell application` uygulamayı kendiliğinden açar.
///
/// Eşzamanlılık: yalnızca `NowPlayingService`'in seri kuyruğunda kullanılır.
nonisolated final class AppleScriptBridge: @unchecked Sendable {
    let source: PlayerSource
    private(set) var access: AutomationAccess = .unknown
    private var compiled: [String: NSAppleScript] = [:]

    init(source: PlayerSource) { self.source = source }

    /// Çalan şarkıyı okur. Uygulama kapalıysa nil.
    func snapshot() -> PlayerSnapshot? {
        guard source.isRunning, let result = run(Self.stateScript(for: source), cache: true) else { return nil }
        return parse(result)
    }

    func send(_ command: PlayerCommand) {
        guard source.isRunning else { return }
        let id = source.bundleID
        switch command {
        case .playPause: _ = run("tell application id \"\(id)\" to playpause", cache: true)
        case .next: _ = run("tell application id \"\(id)\" to next track", cache: true)
        case .previous: _ = run("tell application id \"\(id)\" to previous track", cache: true)
        case .seek(let seconds):
            guard seconds.isFinite else { return }
            let clamped = max(0, seconds)
            _ = run("tell application id \"\(id)\" to set player position to \(String(format: "%.2f", clamped))", cache: false)
        }
    }

    /// Müzik uygulamasındaki kapak görselinin verisi (Spotify adres verir, bu kullanılmaz).
    func artworkData() -> Data? {
        guard source == .appleMusic, source.isRunning,
              let result = run(Self.musicArtworkScript, cache: true) else { return nil }
        let data = result.data
        return data.isEmpty ? nil : data
    }

    // MARK: -

    private func run(_ source: String, cache: Bool) -> NSAppleEventDescriptor? {
        let script: NSAppleScript
        if cache, let existing = compiled[source] {
            script = existing
        } else {
            guard let created = NSAppleScript(source: source) else { return nil }
            var error: NSDictionary?
            created.compileAndReturnError(&error)
            if cache { compiled[source] = created }
            script = created
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if let error {
            // -1743: kullanıcı otomasyon iznini vermedi.
            if (error[NSAppleScript.errorNumber] as? Int) == -1743 { access = .denied }
            return nil
        }
        access = .granted
        return result
    }

    private func parse(_ list: NSAppleEventDescriptor) -> PlayerSnapshot? {
        guard list.numberOfItems >= 1, let stateText = list.atIndex(1)?.stringValue else { return nil }
        let state: PlaybackState
        switch stateText {
        case "playing", "kPSP": state = .playing
        case "paused", "kPSp": state = .paused
        default: state = .stopped
        }
        guard state != .stopped, list.numberOfItems >= 8 else {
            return PlayerSnapshot(source: source, state: .stopped, track: nil, position: 0)
        }
        func text(_ index: Int, max length: Int = 300) -> String {
            String((list.atIndex(index)?.stringValue ?? "").prefix(length))
        }
        func number(_ index: Int) -> Double {
            let value = list.atIndex(index)?.doubleValue ?? 0
            return value.isFinite ? max(0, value) : 0
        }
        let id = text(7, max: 200)
        let artwork = URL(string: text(8, max: 500)).flatMap { ArtworkLoader.isAllowed($0) ? $0 : nil }
        let track = Track(id: id.isEmpty ? "\(text(2))—\(text(3))" : id,
                          title: text(2), artist: text(3), album: text(4),
                          duration: number(5), artworkURL: artwork)
        return PlayerSnapshot(source: source, state: state, track: track, position: number(6))
    }

    private static func stateScript(for source: PlayerSource) -> String {
        switch source {
        case .spotify:
            return """
            tell application id "com.spotify.client"
                set ps to (player state as string)
                if ps is "stopped" then return {ps}
                set t to current track
                return {ps, (name of t), (artist of t), (album of t), ((duration of t) / 1000), (player position), (id of t), (artwork url of t)}
            end tell
            """
        case .appleMusic:
            return """
            tell application id "com.apple.Music"
                set ps to (player state as string)
                if ps is "stopped" then return {ps}
                set t to current track
                return {ps, (name of t), (artist of t), (album of t), (duration of t), (player position), (persistent ID of t), ""}
            end tell
            """
        }
    }

    private static let musicArtworkScript = """
    tell application id "com.apple.Music"
        try
            return data of artwork 1 of current track
        end try
        return missing value
    end tell
    """
}
