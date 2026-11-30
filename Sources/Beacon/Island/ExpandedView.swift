import SwiftUI

/// Açık ada: üstte sekmeler (solda tek sıra) ve duruma göre sağ üst bilgi,
/// altta seçili sekme.
struct ExpandedView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var player: NowPlayingService
    @ObservedObject var prefs: Preferences

    var body: some View {
        let notch = model.geometry.notchSize
        VStack(spacing: 0) {
            header(notch: notch)
            content
                .padding(.horizontal, Design.inset)
                .padding(.top, 6)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .id(model.visibleTab)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(x: CGFloat(model.tabDirection) * 24)),
                    removal: .opacity))
        }
        .background {
            if !PreviewRenderer.isRendering {
                SwipeCatcher(enabled: prefs.swipeTabs && !model.tabScrollsHorizontally) { offset in
                    model.selectAdjacentTab(offset)
                }
            }
        }
    }

    private func header(notch: CGSize) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 1) {
                ForEach(model.tabs) { tab in
                    Button { model.select(tab) } label: { Image(systemName: tab.symbol) }
                        .buttonStyle(TabButtonStyle(selected: model.visibleTab == tab))
                        .help(tab.title)
                        .accessibilityLabel(tab.title)
                }
            }
            Spacer(minLength: notch.width * 0.5)
            HeaderAccessory(model: model, player: player, prefs: prefs,
                            timer: model.features.pomodoro, shelf: model.features.shelf,
                            clipboard: model.features.clipboard)
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .frame(height: max(notch.height, 30))
    }

    @ViewBuilder
    private var content: some View {
        let features = model.features
        switch model.visibleTab {
        case .search: SearchTabView(model: model, search: features.search)
        case .assistant: AssistantTabView(model: model, assistant: features.assistant)
        case .music:
            if player.hasTrack {
                ExpandedPlayerView(player: player, activities: model.activities, prefs: prefs)
            } else {
                IdleView(player: player, activities: model.activities, weather: features.weather, prefs: prefs)
            }
        case .calendar: CalendarTabView(calendar: features.calendar)
        case .timer: TimerTabView(timer: features.pomodoro)
        case .notes: NotesTabView(model: model, notes: features.notes)
        case .shelf: ShelfTabView(shelf: features.shelf)
        case .history: HistoryTabView(model: model, clipboard: features.clipboard, screenshots: features.screenshots)
        case .mirror: MirrorTabView(mirror: features.mirror)
        }
    }
}

/// Sekme simgesi: seçiliyse beyaz ve koyu gri dairede, değilse gri.
private struct TabButtonStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .symbolRenderingMode(.monochrome)
            .symbolVariant(.none)
            // Saydam beyaz yerine opak gri: katmanlı simgelerde üst üste binip parlamasın.
            .foregroundStyle(selected ? Color.white : Color(white: 0.6))
            .frame(width: 22, height: 22)
            .background(Circle().fill(Color.white.opacity(selected ? 0.16 : 0)).frame(width: 21, height: 21))
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Başlığın sağı: sekmeye göre tarih, çalan uygulama, zamanlayıcı modu, kısayol…
private struct HeaderAccessory: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var player: NowPlayingService
    @ObservedObject var prefs: Preferences
    @ObservedObject var timer: PomodoroTimer
    @ObservedObject var shelf: ShelfStore
    @ObservedObject var clipboard: ClipboardHistory

    var body: some View {
        switch model.visibleTab {
        case .music where player.hasTrack:
            HStack(spacing: 8) {
                if let icon = player.source?.appIcon {
                    Image(nsImage: icon).resizable().frame(width: 15, height: 15)
                }
                Waveform(color: player.accent.readableOnDark(), isPlaying: player.isPlaying, maxHeight: 11, barWidth: 2.4)
            }
        case .music, .calendar:
            Text(Date(), format: .dateTime.day().month(.wide).weekday(.abbreviated))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Design.secondaryText)
        case .timer:
            let tint = timer.mode == .work ? Design.focus : Design.rest
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(timer.mode == .work ? L.t("Odak", "Focus") : L.t("Mola", "Break"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Design.secondaryText)
            }
        case .shelf where !shelf.items.isEmpty:
            Text(L.t("\(shelf.items.count) dosya", shelf.items.count == 1 ? "1 file" : "\(shelf.items.count) files"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Design.secondaryText)
        case .assistant:
            HStack(spacing: 8) {
                Text(prefs.aiProvider.presets.first { $0.id == prefs.aiModel(for: prefs.aiProvider) }?.name
                     ?? prefs.aiModel(for: prefs.aiProvider))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Design.secondaryText)
                    .lineLimit(1)
                if prefs.assistantHotkey != .off { HotkeyBadge(text: prefs.assistantHotkey.title) }
            }
        case .search where prefs.searchHotkey != .off:
            HotkeyBadge(text: prefs.searchHotkey.badge)
        case .history:
            HStack(spacing: 8) {
                if prefs.clipboardHotkey != .off { HotkeyBadge(text: prefs.clipboardHotkey.title) }
                HistorySegment(showScreenshots: $clipboard.showScreenshots)
            }
        default:
            EmptyView()
        }
    }
}

/// "Pano | Görüntüler" seçici.
private struct HistorySegment: View {
    @Binding var showScreenshots: Bool

    var body: some View {
        HStack(spacing: 0) {
            segment(L.t("Pano", "Clipboard"), selected: !showScreenshots) { showScreenshots = false }
            segment(L.t("Görüntüler", "Screenshots"), selected: showScreenshots) { showScreenshots = true }
        }
        .padding(2)
        .background(Capsule().fill(Design.card))
    }

    private func segment(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { withAnimation(Design.content) { action() } }) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(selected ? Design.primaryText : Design.secondaryText)
                .padding(.horizontal, 9)
                .frame(height: 19)
                .background(Capsule().fill(Color.white.opacity(selected ? 0.14 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// İki parmak yatay kaydırmayla sekme değiştirme.
private struct SwipeCatcher: NSViewRepresentable {
    let enabled: Bool
    let onSwipe: (Int) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onSwipe = onSwipe
        view.enabled = enabled
        return view
    }

    func updateNSView(_ nsView: CatcherView, context: Context) {
        nsView.onSwipe = onSwipe
        nsView.enabled = enabled
    }

    final class CatcherView: NSView {
        var onSwipe: ((Int) -> Void)?
        var enabled = true
        private var accumulated: CGFloat = 0
        private var fired = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            monitor.map(NSEvent.removeMonitor)
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event) }
                return event
            }
        }

        private var monitor: Any?

        private func handle(_ event: NSEvent) {
            guard enabled, event.window === window, event.hasPreciseScrollingDeltas else { return }
            if event.phase == .began { accumulated = 0; fired = false }
            guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return }
            accumulated += event.scrollingDeltaX
            if !fired, abs(accumulated) > 60 {
                fired = true
                onSwipe?(accumulated > 0 ? -1 : 1)
            }
            if event.phase == .ended || event.phase == .cancelled { accumulated = 0; fired = false }
        }

        override func removeFromSuperview() {
            monitor.map(NSEvent.removeMonitor)
            monitor = nil
            super.removeFromSuperview()
        }
    }
}
