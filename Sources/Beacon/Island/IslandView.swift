import SwiftUI

/// Adanın tamamı: durumuna göre boyutlanan biçim ve içindeki içerik.
struct IslandView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var player: NowPlayingService
    @ObservedObject var activities: ActivityCenter
    @ObservedObject var prefs: Preferences

    var body: some View {
        let state = model.state
        let size = model.bodySize(for: state)
        let corners = model.corners
        let shape = IslandShape(topRadius: corners.top, bottomRadius: corners.bottom)

        ZStack(alignment: .top) {
            glow(state: state, shape: shape, size: size)
            ZStack(alignment: .top) {
                IslandBackground(style: prefs.islandStyle, accent: player.accent, notchHeight: model.geometry.notchSize.height)
                content(state: state)
                    .frame(width: size.width - corners.top * 2, height: size.height, alignment: .top)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .overlay {
                if prefs.rimLight && state != .closed {
                    shape.stroke(LinearGradient(colors: [.clear, .white.opacity(0.22)], startPoint: .top, endPoint: .bottom),
                                 lineWidth: 1)
                }
            }
            .overlay {
                if model.isDropTargeted {
                    shape.stroke(Design.download, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                }
            }
            .shadow(color: .black.opacity(state == .closed ? 0 : 0.35), radius: 12, y: 6)
        }
        .frame(width: Design.windowSize.width, height: Design.windowSize.height, alignment: .top)
        .animation(model.isExpanded ? Design.open : Design.close, value: state)
        .animation(Design.content, value: size)
        .modifier(FileDrop(onFiles: loadFiles))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, prefs.locale)
    }

    @ViewBuilder
    private func content(state: IslandState) -> some View {
        switch state {
        case .closed:
            Color.clear
        case .compact:
            CompactView(model: model, player: player, timer: model.features.pomodoro, prefs: prefs)
                .transition(.opacity)
        case .activity:
            if let activity = activities.current {
                ActivityView(activity: activity, notch: model.geometry.notchSize,
                             actions: ActivityActions(
                                startTimer: { model.features.pomodoro.start() },
                                dismiss: { activities.dismiss() },
                                addToShelf: { model.features.shelf.add($0) }),
                             artwork: player.artwork, accent: player.accent)
                    .id(activity.kind)
                    .transition(.pop)
            }
        case .expanded:
            ExpandedView(model: model, player: player, prefs: prefs)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        }
    }

    /// Kapak rengine uyan parıltı (müzik) ya da etkinlik rengi.
    @ViewBuilder
    private func glow(state: IslandState, shape: IslandShape, size: CGSize) -> some View {
        let color: Color? = {
            switch state {
            case .activity: return activities.current?.glow
            case .compact: return prefs.adaptiveGlow && player.isPlaying ? player.accent : nil
            default: return nil
            }
        }()
        // Görüntü yakalama bulanıklığı çizmediği için önizlemelerde parıltı yok.
        if let color, !Design.reduceMotion, !PreviewRenderer.isRendering {
            shape.fill(color)
                .frame(width: size.width, height: size.height)
                .blur(radius: 24)
                .opacity(0.55)
                .offset(y: 12)
                .transition(.opacity)
        }
    }

    private func loadFiles(from providers: [NSItemProvider]) {
        for provider in providers.prefix(40) where provider.hasItemConformingToTypeIdentifier("public.file-url") {
            let shelf = model.features.shelf
            _ = provider.loadObject(ofClass: URL.self, completionHandler: offMain { url, _ in
                guard let url, url.isFileURL else { return }
                DispatchQueue.main.async { shelf.add([url]) }
            })
        }
    }
}

/// Müzik çalarken ya da zamanlayıcı çalışırken çentiğin iki yanı.
private struct CompactView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var player: NowPlayingService
    @ObservedObject var timer: PomodoroTimer
    @ObservedObject var prefs: Preferences

    var body: some View {
        let notch = model.geometry.notchSize
        HStack(spacing: 0) {
            left.frame(width: Design.compactSideWidth - 4)
            Spacer(minLength: notch.width)
            right.frame(width: Design.compactSideWidth - 4)
        }
        .frame(height: notch.height)
    }

    @ViewBuilder
    private var left: some View {
        if let live = model.liveActivity, !model.showsMusicInCompact {
            Image(systemName: live.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(live.tint.color)
        } else if model.showsMusicInCompact {
            ArtworkView(image: player.artwork, size: 20, cornerRadius: 5, dimmed: !player.isPlaying)
        } else if model.showsTimerInCompact {
            ProgressRing(fraction: timer.progress, tint: timer.mode == .work ? Design.focus : Design.rest,
                         diameter: 16, lineWidth: 2.5)
        }
    }

    @ViewBuilder
    private var right: some View {
        if let live = model.liveActivity, !model.showsMusicInCompact {
            if let progress = live.progress {
                ProgressRing(fraction: progress, tint: live.tint.color, diameter: 14, lineWidth: 2.2)
            } else {
                PulsingDot(color: live.tint.color)
            }
        } else if model.showsTimerInCompact && !player.isPlaying {
            Text(PomodoroTimer.format(timer.remaining))
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(timer.mode == .work ? Design.focus : Design.rest)
                .fixedSize()
        } else if model.showsMusicInCompact {
            if prefs.showWaveform {
                Waveform(color: player.accent.readableOnDark(), isPlaying: player.isPlaying, maxHeight: 12, barWidth: 2.2)
            } else {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Design.secondaryText)
            }
        }
    }
}

/// Çentiğe dosya bırakma. Tanıtım çizimlerinde kapalı: Xcode 27 ile ImageRenderer
/// bırakma alanını sarı yer tutucu olarak çiziyor.
private struct FileDrop: ViewModifier {
    let onFiles: ([NSItemProvider]) -> Void

    func body(content: Content) -> some View {
        if PreviewRenderer.isRendering {
            content
        } else {
            content.onDrop(of: [.fileURL], isTargeted: nil) { providers in
                onFiles(providers)
                return true
            }
        }
    }
}
