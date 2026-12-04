# Security / Güvenlik

**Reporting:** please use GitHub's *Report a vulnerability* (private vulnerability
reporting) on this repository. Don't open a public issue for security problems.

**Bildirim:** güvenlik açıklarını bu depodaki *Report a vulnerability* (özel bildirim)
ile ilet; herkese açık issue açma.

If that doesn't work for you / Bu mümkün değilse: muratdenizdemir.dev@gmail.com

## Design / Tasarım

- **Sandboxed app.** Beacon runs in the macOS App Sandbox with only the entitlements
  it needs: Apple Events limited to Spotify and Music; read-only access to Downloads
  (to notice AirDrop and download progress) and to folders you pick; calendar,
  camera, microphone, Bluetooth and outgoing network.
- **Helper service.** Brightness and headphone battery are read by a small XPC
  service inside the app bundle. It only accepts connections from Beacon signed with
  the same certificate (Developer ID team, local certificate, or — for ad-hoc
  builds — the exact code hash of the containing app). It has no network access and
  writes no files.
- **No data collection.** Beacon only goes online for Spotify album art (HTTPS,
  fixed hosts, size-limited) and, if enabled, the weather (Open-Meteo, city name
  only). The optional AI assistant sends only what you type to the provider you chose,
  using your own API key stored in the Keychain.
- **Clipboard history** is off by default, memory-only, and skips password managers,
  concealed/transient pasteboard types and apps you exclude.
- **Untrusted input** (`beacon://` URLs, app names, server errors) is validated,
  rate-limited and stripped of control and bidirectional characters before display.
  Meeting "Join" buttons open only HTTPS links to known meeting providers.
- **Updates** come through Sparkle over HTTPS and must be signed with the EdDSA
  key matching `SUPublicEDKey`; unsigned updates are rejected.
- **Concurrency.** Code compiles in Swift 6 language mode with main-actor default
  isolation; system callbacks that may arrive on background threads are marked
  `offMain` so touching UI state from them is a compile error.
