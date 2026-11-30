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
                        .padding(.leading, 18)
                        .padding(.trailing, 12)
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
                .frame(width: Design.activitySideWidth, alignment: .center)
            Spacer(minLength: notch.width)
            trailing
                .frame(width: Design.activitySideWidth, alignment: .center)
        }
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
            HStack(spacing: 6) {
                symbolView(state.onPower ? "bolt.fill" : "powerplug.fill", tint: state.onPower ? Design.charging : Design.secondaryText)
                Text(state.onPower ? L.t("Şarj", "Charging") : L.t("Pil", "Battery"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.primaryText)
            }
            .fixedSize()
        case .lowBattery:
            Text(L.t("Pil zayıf", "Low battery"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Design.warning)
                .fixedSize()
        case .mediaInUse(let kind):
            HStack(spacing: 8) {
                symbolView("video.fill", tint: kind == .camera ? Design.charging : Design.tertiaryText)
                symbolView("mic.fill", tint: kind == .microphone ? .orange : Design.tertiaryText)
            }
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
            levelRow(muted ? 0 : Double(level), tint: Design.primaryText)
        case .brightness(let level):
            levelRow(Double(level), tint: Design.sun)
        case .battery(let state):
            HStack(spacing: 7) {
                percent(state.level, color: Design.primaryText)
                BatteryGlyph(level: state.level, charging: state.onPower)
            }
            .fixedSize()
        case .lowBattery(let state):
            HStack(spacing: 7) {
                percent(state.level, color: Design.primaryText)
                BatteryGlyph(level: state.level, charging: false)
            }
            .fixedSize()
        case .mediaInUse:
            Text(L.t("Kullanımda", "In use"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Design.primaryText)
                .fixedSize()
        case .download(_, let fraction, let finished):
            if finished {
                Text(L.t("İndi", "Done")).font(.system(size: 13, weight: .semibold)).foregroundStyle(Design.charging).fixedSize()
            } else {
                HStack(spacing: 6) {
                    ProgressRing(fraction: fraction, tint: Design.download, diameter: 16, lineWidth: 2.5)
                    percent(Int((fraction * 100).rounded()), color: Design.primaryText)
                }
                .fixedSize()
            }
        default:
            EmptyView()
        }
    }

    /// Ses/parlaklık: ince çubuk ve yüzde.
    private func levelRow(_ level: Double, tint: Color) -> some View {
        HStack(spacing: 7) {
            LevelBar(level: level, tint: tint).frame(width: 42)
            percent(Int((level * 100).rounded()), color: Design.secondaryText)
                .fixedSize()
                .frame(width: 36, alignment: .leading)
        }
    }

    /// Türkçede "%80", İngilizcede "80%".
    private func percent(_ value: Int, color: Color) -> some View {
        Text(L.t("%\(value)", "\(value)%"))
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(color)
            .contentTransition(.numericText())
    }

    private func symbolView(_ name: String, tint: Color = Design.primaryText) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tint)
            .contentTransition(.symbolEffect(.replace))
    }

    // MARK: Büyük kartlar

    @ViewBuilder
    private var tall: some View {
        switch activity {
        case .headphones(let name, let kind, let connected, let battery):
            HStack(spacing: 14) {
                Image(systemName: kind.symbol)
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(Design.primaryText)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    title(name)
                    HStack(spacing: 5) {
                        Circle().fill(connected ? Design.charging : Design.tertiaryText).frame(width: 6, height: 6)
                        subtitle(connected ? L.t("Bağlandı", "Connected") : L.t("Bağlantı kesildi", "Disconnected"))
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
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
                CardIcon(symbol: "video.fill", tint: Design.join)
                titles(event.title, L.t("\(minutesUntil(event.start)) dk sonra başlıyor", "Starts in \(minutesUntil(event.start)) min"))
                Spacer(minLength: 4)
                if let link = event.meetingLink {
                    JoinButton(url: link) { actions.dismiss?() }
                }
                closeButton
            }
        case .trackChanged(let track):
            HStack(spacing: 12) {
                ArtworkView(image: artwork, size: 38, cornerRadius: 9)
                    .shadow(color: accent.opacity(0.6), radius: 8)
                titles(track.title, track.artist)
                Spacer(minLength: 4)
                Waveform(color: accent.readableOnDark(), isPlaying: true, maxHeight: 12, barWidth: 2.4)
            }
        case .timerFinished(let finished):
            let next = finished == .work ? Design.rest : Design.focus
            HStack(spacing: 10) {
                CardIcon(symbol: finished == .work ? "cup.and.saucer.fill" : "brain.head.profile", tint: next)
                titles(finished == .work ? L.t("Odaklanma bitti", "Focus session done") : L.t("Mola bitti", "Break is over"),
                       finished == .work ? L.t("Kısa bir mola zamanı", "Time for a short break")
                                         : L.t("Yeni bir odak turuna hazır mısın?", "Ready for another round?"))
                Spacer(minLength: 4)
                Button {
                    actions.startTimer?()
                    actions.dismiss?()
                } label: {
                    Label(finished == .work ? L.t("Molayı başlat", "Start break") : L.t("Odaklanmayı başlat", "Start focus"),
                          systemImage: "play.fill")
                }
                .buttonStyle(PillButtonStyle(tint: next.opacity(0.85)))
                closeButton
            }
        case .audioOutput(let name, let symbol):
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(Design.primaryText)
                    .frame(width: 36)
                titles(name, L.t("Ses buradan çalıyor", "Now playing audio"))
                Spacer(minLength: 4)
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.secondaryText)
            }
        case .live(let live):
            HStack(spacing: 10) {
                CardIcon(symbol: live.finished ? "checkmark" : live.symbol, tint: live.finished ? Design.charging : live.tint.color)
                titles(live.title, live.subtitle)
                Spacer(minLength: 4)
                if let progress = live.progress, !live.finished {
                    HStack(spacing: 7) {
                        ProgressRing(fraction: progress, tint: live.tint.color, diameter: 19, lineWidth: 3)
                        percent(Int((progress * 100).rounded()), color: Design.primaryText)
                    }
                }
            }
        default:
            EmptyView()
        }
    }

    private var closeButton: some View {
        Button { actions.dismiss?() } label: {
            Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Design.primaryText)
        .frame(width: 24, height: 24)
        .contentShape(Rectangle())
        .help(L.t("Kapat", "Dismiss"))
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13.5, weight: .bold))
            .foregroundStyle(Design.primaryText)
            .lineLimit(1)
    }

    private func subtitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Design.secondaryText)
            .lineLimit(1)
    }

    private func titles(_ main: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title(main)
            if !detail.isEmpty { subtitle(detail) }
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
