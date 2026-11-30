import SwiftUI

/// Müzik sekmesi: parlayan kapak, şarkı bilgisi, varsa kulaklık pilleri,
/// tam genişlikte ilerleme ve ortada kontroller.
struct ExpandedPlayerView: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var activities: ActivityCenter
    @ObservedObject var prefs: Preferences

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Button { player.source?.open() } label: {
                    ArtworkView(image: player.artwork, size: 64, cornerRadius: 14)
                        .shadow(color: player.accent.opacity(0.55), radius: 12)
                }
                .buttonStyle(.plain)
                .help(player.source.map { L.t("\($0.displayName) uygulamasını aç", "Open \($0.displayName)") } ?? "")

                VStack(alignment: .leading, spacing: 3) {
                    Text(player.track?.title ?? "")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Design.primaryText)
                    Text(player.track?.artist ?? "")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Design.secondaryText)
                    if let album = player.track?.album, !album.isEmpty {
                        Text(album)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Design.tertiaryText)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if let status = activities.headphoneStatus {
                    headphones(status)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .frame(height: 64)

            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                PlaybackProgress(duration: player.track?.duration ?? 0,
                                 position: player.position(at: context.date),
                                 accent: player.accent.readableOnDark()) { player.send(.seek($0)) }
            }
            .padding(.top, 18)

            HStack(spacing: 46) {
                Button { player.send(.previous) } label: { Image(systemName: "backward.fill") }
                    .buttonStyle(ControlButtonStyle(size: 19))
                Button { player.send(.playPause) } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(ControlButtonStyle(size: 24))
                Button { player.send(.next) } label: { Image(systemName: "forward.fill") }
                    .buttonStyle(ControlButtonStyle(size: 19))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
        }
        .animation(Design.content, value: activities.headphoneStatus)
    }

    /// Sağ üst: kulaklığın adı, altında (biliniyorsa) Sol · Sağ · Kutu halkaları.
    private func headphones(_ status: HeadphoneStatus) -> some View {
        let chips = prefs.headphoneBattery ? BatteryRing.chips(for: status.battery, kind: status.kind) : []
        let showsRings = chips.contains { $0.level != nil }
        return VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: status.kind.symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(status.name)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .foregroundStyle(Design.secondaryText)
            .frame(maxWidth: 200, alignment: .trailing)
            if showsRings {
                HStack(spacing: 6) {
                    ForEach(chips, id: \.self) { chip in
                        BatteryRing(level: chip.level, label: chip.label, diameter: 29)
                    }
                }
            }
        }
        .help(status.name)
    }
}

/// Oynatıcı kontrolleri: dairesiz, düz simge; üzerine gelince hafif parlar.
private struct ControlButtonStyle: ButtonStyle {
    let size: CGFloat
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(Design.primaryText)
            .frame(width: 40, height: 32)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Hiçbir şey çalmıyorken: büyük saat, varsa hava durumu; sağda oynatıcıları açma.
struct IdleView: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var activities: ActivityCenter
    @ObservedObject var weather: WeatherService
    @ObservedObject var prefs: Preferences

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                        .font(.system(size: 50, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Design.primaryText)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if prefs.weatherEnabled, let now = weather.current {
                        HStack(spacing: 7) {
                            Image(systemName: now.symbol).symbolRenderingMode(.multicolor).frame(width: 20)
                            Text("\(Int(now.temperature.rounded()))°").foregroundStyle(Design.primaryText)
                            Text("\(now.city) · \(now.summary)").foregroundStyle(Design.secondaryText)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    }
                    if let headphones = activities.headphoneStatus {
                        HeadphoneSummary(status: prefs.headphoneBattery ? headphones
                                         : HeadphoneStatus(name: headphones.name, kind: headphones.kind, battery: HeadphoneBatteryLevels()))
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .animation(Design.content, value: activities.headphoneStatus)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 10) {
                Text(L.t("Şu an bir şey çalmıyor", "Nothing is playing"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Design.secondaryText)
                HStack(spacing: 8) {
                    ForEach(Self.installedPlayers.filter(isEnabled), id: \.self) { source in
                        Button { source.open() } label: {
                            Label {
                                Text(source.displayName)
                            } icon: {
                                if let icon = source.appIcon { Image(nsImage: icon).resizable().frame(width: 14, height: 14) }
                            }
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                }
                if player.access.values.contains(.denied) {
                    Button { SystemSettings.open(.automation) } label: {
                        Label(L.t("Otomasyon izni gerekli", "Automation access needed"), systemImage: "exclamationmark.triangle.fill")
                    }
                    .buttonStyle(PillButtonStyle(tint: Design.warning))
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
    }

    static var installedPlayers: [PlayerSource] { PlayerSource.allCases.filter(\.isInstalled) }

    private func isEnabled(_ source: PlayerSource) -> Bool {
        switch source {
        case .spotify: return prefs.spotifyEnabled
        case .appleMusic: return prefs.appleMusicEnabled
        }
    }
}
