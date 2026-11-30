import SwiftUI

/// Müzik sekmesi: kapak, şarkı bilgisi, ilerleme ve kontroller.
struct ExpandedPlayerView: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var prefs: Preferences

    var body: some View {
        HStack(spacing: 16) {
            Button { player.source?.open() } label: {
                ArtworkView(image: player.artwork, size: 112, cornerRadius: 16)
                    .shadow(color: player.accent.opacity(0.45), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .help(player.source.map { L.t("\($0.displayName) uygulamasını aç", "Open \($0.displayName)") } ?? "")

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(player.track?.title ?? "")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Design.primaryText)
                        Text(player.track?.artist ?? "")
                            .font(.system(size: 13))
                            .foregroundStyle(Design.secondaryText)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    if let source = player.source, let icon = source.appIcon {
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20).opacity(0.85)
                    }
                }
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    PlaybackProgress(duration: player.track?.duration ?? 0,
                                     position: player.position(at: context.date),
                                     accent: player.accent.readableOnDark()) { player.send(.seek($0)) }
                }
                HStack(spacing: 18) {
                    Spacer()
                    Button { player.send(.previous) } label: { Image(systemName: "backward.fill") }
                        .buttonStyle(IslandButtonStyle(diameter: 34))
                    Button { player.send(.playPause) } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(IslandButtonStyle(diameter: 42, filled: true))
                    Button { player.send(.next) } label: { Image(systemName: "forward.fill") }
                        .buttonStyle(IslandButtonStyle(diameter: 34))
                    Spacer()
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

/// Hiçbir şey çalmıyorken: saat, tarih, hava durumu ve sıradaki etkinlik.
struct IdleView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var player: NowPlayingService
    @ObservedObject var calendar: CalendarService
    @ObservedObject var weather: WeatherService
    @ObservedObject var prefs: Preferences

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                TimelineView(.everyMinute) { context in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.date, format: .dateTime.hour().minute())
                            .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Design.primaryText)
                        Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Design.secondaryText)
                    }
                }
                if let now = weather.current {
                    HStack(spacing: 6) {
                        Image(systemName: now.symbol).symbolRenderingMode(.multicolor)
                        Text("\(Int(now.temperature.rounded()))° · \(now.summary) · \(now.city)").lineLimit(1)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Design.secondaryText)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 10) {
                if prefs.calendarEnabled, let next = calendar.events.first {
                    nextEvent(next)
                }
                nothingPlaying
            }
            .frame(maxWidth: 260, alignment: .trailing)
        }
        .frame(maxHeight: .infinity)
    }

    private func nextEvent(_ event: CalendarEvent) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 3, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Design.primaryText).lineLimit(1)
                Text(event.start, format: .dateTime.hour().minute())
                    .font(.system(size: 11)).foregroundStyle(Design.secondaryText)
            }
            if let link = event.meetingLink { JoinButton(url: link) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Design.card))
    }

    private var nothingPlaying: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Text(L.t("Şu an bir şey çalmıyor", "Nothing is playing"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Design.tertiaryText)
            HStack(spacing: 6) {
                ForEach(PlayerSource.allCases.filter { $0.isInstalled && isEnabled($0) }, id: \.self) { source in
                    Button { source.open() } label: {
                        HStack(spacing: 5) {
                            if let icon = source.appIcon { Image(nsImage: icon).resizable().frame(width: 14, height: 14) }
                            Text(source.displayName)
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                }
            }
            if player.access.values.contains(.denied) {
                Button {
                    SystemSettings.open(.automation)
                } label: {
                    Label(L.t("Otomasyon izni gerekli", "Automation access needed"), systemImage: "exclamationmark.triangle.fill")
                }
                .buttonStyle(PillButtonStyle(tint: Design.warning))
            }
        }
    }

    private func isEnabled(_ source: PlayerSource) -> Bool {
        switch source {
        case .spotify: return prefs.spotifyEnabled
        case .appleMusic: return prefs.appleMusicEnabled
        }
    }
}
