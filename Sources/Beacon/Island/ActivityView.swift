import SwiftUI

/// Kartlardaki düğmelerin yapacağı işler.
struct ActivityActions {
    var startTimer: (() -> Void)?
    var dismiss: (() -> Void)?
    var addToShelf: (([URL]) -> Void)?
}

/// Kısa süreli etkinlik kartı. Küçük kartlarda içerik çentiğin iki yanına
/// ("kulaklar") yerleşir; büyük kartlar çentiğin altına doğru uzar.
struct ActivityView: View {
    let activity: Activity
    let notch: CGSize
    let actions: ActivityActions
    let artwork: NSImage?
    let accent: Color

    var body: some View {
        switch activity {
        case .airDrop(let transfer):
            AirDropActivityView(transfer: transfer, notch: notch, addToShelf: actions.addToShelf,
                                dismiss: { actions.dismiss?() })
        default:
            if activity.isTall {
                VStack(spacing: 0) {
                    Color.clear.frame(height: notch.height)
                    tall
                        .padding(.horizontal, 14)
                        .frame(maxHeight: .infinity)
                }
            } else {
                ears
            }
        }
    }

    // MARK: Kulaklar

    private var ears: some View {
        HStack(spacing: 0) {
            leading
                .frame(width: Design.activitySideWidth - 8, alignment: .center)
            Spacer(minLength: notch.width)
            trailing
                .frame(width: Design.activitySideWidth - 8, alignment: .center)
        }
        .padding(.horizontal, 4)
        .frame(height: notch.height)
    }

    @ViewBuilder
    private var leading: some View {
        switch activity {
        case .volume(_, _, let symbol):
            symbolView(symbol)
        case .brightness:
            symbolView("sun.max.fill", tint: Design.sun)
        case .battery(let state):
            symbolView(state.onPower ? "bolt.fill" : "powerplug", tint: state.onPower ? Design.charging : Design.secondaryText)
        case .lowBattery:
            symbolView("battery.25percent", tint: Design.warning)
        case .mediaInUse(let kind):
            symbolView(kind == .camera ? "video.fill" : "mic.fill", tint: kind == .camera ? Design.charging : .orange)
        case .download(_, _, let finished):
            symbolView(finished ? "checkmark.circle.fill" : "arrow.down.circle.fill", tint: finished ? Design.charging : Design.download)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch activity {
        case .volume(let level, let muted, _):
            LevelBar(level: muted ? 0 : Double(level), tint: Design.primaryText)
        case .brightness(let level):
            LevelBar(level: Double(level), tint: Design.sun)
        case .battery(let state):
            HStack(spacing: 4) {
                Text("\(state.level)").font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(state.onPower ? Design.charging : Design.primaryText)
                BatteryGlyph(level: state.level, charging: state.onPower).scaleEffect(0.8)
            }
            .fixedSize()
        case .lowBattery(let state):
            Text("%\(state.level)").font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(Design.warning)
                .fixedSize()
        case .mediaInUse(let kind):
            PulsingDot(color: kind == .camera ? Design.charging : .orange)
        case .download(_, let fraction, let finished):
            if finished {
                Text(L.t("İndi", "Done")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Design.charging).fixedSize()
            } else {
                ProgressRing(fraction: fraction, tint: Design.download)
            }
        default:
            EmptyView()
        }
    }

    private func symbolView(_ name: String, tint: Color = Design.primaryText) -> some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(tint)
            .contentTransition(.symbolEffect(.replace))
    }

    // MARK: Büyük kartlar

    @ViewBuilder
    private var tall: some View {
        switch activity {
        case .headphones(let name, let kind, let connected, let battery):
            HStack(spacing: 10) {
                CardIcon(symbol: kind.symbol, tint: connected ? Design.primaryText : Design.secondaryText)
                titles(name, connected ? L.t("Bağlandı", "Connected") : L.t("Bağlantı kesildi", "Disconnected"))
                Spacer(minLength: 6)
                if connected, let battery {
                    HStack(spacing: 8) {
                        ForEach(BatteryRing.chips(for: battery, kind: kind), id: \.self) { chip in
                            BatteryRing(level: chip.level, label: chip.label)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
        case .meetingSoon(let event):
            HStack(spacing: 10) {
                CardIcon(symbol: "calendar", tint: event.color)
                titles(event.title, L.t("\(minutesUntil(event.start)) dk sonra başlıyor", "Starts in \(minutesUntil(event.start)) min"))
                Spacer(minLength: 6)
                if let link = event.meetingLink {
                    JoinButton(url: link) { actions.dismiss?() }
                }
            }
        case .trackChanged(let track):
            HStack(spacing: 10) {
                ArtworkView(image: artwork, size: 40, cornerRadius: 9)
                titles(track.title, track.artist)
                Spacer(minLength: 6)
                Waveform(color: accent.readableOnDark(), isPlaying: true, maxHeight: 16, barWidth: 3)
            }
        case .timerFinished(let finished):
            HStack(spacing: 10) {
                CardIcon(symbol: finished == .work ? "cup.and.saucer.fill" : "brain.head.profile",
                         tint: finished == .work ? Design.rest : Design.focus)
                titles(finished == .work ? L.t("Kısa bir mola zamanı", "Time for a short break")
                                         : L.t("Yeni bir odak turuna hazır mısın?", "Ready for another round?"),
                       finished == .work ? L.t("Odaklanma tamamlandı", "Focus session done")
                                         : L.t("Mola bitti", "Break is over"))
                Spacer(minLength: 6)
                Button {
                    actions.startTimer?()
                    actions.dismiss?()
                } label: {
                    Label(L.t("Başlat", "Start"), systemImage: "play.fill")
                }
                .buttonStyle(PillButtonStyle(tint: finished == .work ? Design.rest : Design.focus))
            }
        case .audioOutput(let name, let symbol):
            HStack(spacing: 10) {
                CardIcon(symbol: symbol)
                titles(L.t("Ses buradan çalıyor", "Now playing audio"), name)
                Spacer(minLength: 0)
            }
        case .live(let live):
            HStack(spacing: 10) {
                CardIcon(symbol: live.finished ? "checkmark" : live.symbol, tint: live.finished ? Design.charging : live.tint.color)
                titles(live.title, live.subtitle)
                Spacer(minLength: 6)
                if let progress = live.progress, !live.finished {
                    HStack(spacing: 6) {
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Design.secondaryText)
                        ProgressRing(fraction: progress, tint: live.tint.color, diameter: 20, lineWidth: 3)
                    }
                }
            }
        default:
            EmptyView()
        }
    }

    private func titles(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Design.primaryText)
                .lineLimit(1)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Design.secondaryText)
                    .lineLimit(1)
            }
        }
        .layoutPriority(1)
    }

    private func minutesUntil(_ date: Date) -> Int {
        max(1, Int((date.timeIntervalSinceNow / 60).rounded(.up)))
    }
}

/// Ses/parlaklık seviyesi için ince çubuk.
private struct LevelBar: View {
    let level: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Design.track)
                Capsule().fill(tint).frame(width: proxy.size.width * level.clamped(to: 0...1))
            }
        }
        .frame(height: 4)
        .animation(.spring(response: 0.2, dampingFraction: 0.9), value: level)
    }
}
