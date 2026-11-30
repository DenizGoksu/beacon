import AppKit

/// Desteklenen müzik uygulamaları.
nonisolated enum PlayerSource: String, CaseIterable, Hashable, Sendable {
    case spotify
    case appleMusic

    nonisolated var bundleID: String {
        switch self {
        case .spotify: return "com.spotify.client"
        case .appleMusic: return "com.apple.Music"
        }
    }

    @MainActor var displayName: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return L.t("Müzik", "Music")
        }
    }

    /// Uygulamanın çalma durumunu değiştirince yayınladığı dağıtık bildirim.
    var playbackNotification: Notification.Name {
        switch self {
        case .spotify: return Notification.Name("com.spotify.client.PlaybackStateChanged")
        case .appleMusic: return Notification.Name("com.apple.Music.playerInfo")
        }
    }

    nonisolated var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    @MainActor private static var iconCache: [PlayerSource: NSImage] = [:]

    @MainActor var appIcon: NSImage? {
        if let cached = Self.iconCache[self] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        Self.iconCache[self] = icon
        return icon
    }

    func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

nonisolated struct Track: Equatable, Sendable {
    let id: String
    let title: String
    let artist: String
    let album: String
    /// Saniye.
    let duration: Double
    /// Yalnızca Spotify verir; HTTPS ve izin verilen alan adları dışında kullanılmaz.
    let artworkURL: URL?
}

nonisolated enum PlaybackState: Equatable, Sendable {
    case playing, paused, stopped
}

nonisolated enum PlayerCommand: Equatable, Sendable {
    case playPause, next, previous
    case seek(Double)
}

/// Otomasyon (Apple Events) izni.
nonisolated enum AutomationAccess: Equatable, Sendable {
    case unknown, granted, denied
}

/// Bir uygulamadan tek seferde okunan durum.
nonisolated struct PlayerSnapshot: Equatable, Sendable {
    let source: PlayerSource
    let state: PlaybackState
    let track: Track?
    let position: Double
}
