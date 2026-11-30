import SwiftUI

/// Açık ada: üstte sekme düğmeleri (çentiğin iki yanında), altta seçili sekme.
struct ExpandedView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var player: NowPlayingService
    @ObservedObject var prefs: Preferences
    @State private var swipeAccumulator: CGFloat = 0

    var body: some View {
        let notch = model.geometry.notchSize
        VStack(spacing: 0) {
            header(notch: notch)
            content
                .padding(.horizontal, Design.inset)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(model.visibleTab)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(x: CGFloat(model.tabDirection) * 24)),
                    removal: .opacity))
        }
        .background(SwipeCatcher(enabled: prefs.swipeTabs && !model.tabScrollsHorizontally) { offset in
            model.selectAdjacentTab(offset)
        })
    }

    private func header(notch: CGSize) -> some View {
        let tabs = model.tabs
        let split = (tabs.count + 1) / 2
        return HStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(Array(tabs.prefix(split))) { tabButton($0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: notch.width + 12)
            HStack(spacing: 2) {
                ForEach(Array(tabs.dropFirst(split))) { tabButton($0) }
                Button { model.openSettings() } label: { Image(systemName: "gearshape.fill") }
                    .buttonStyle(IslandButtonStyle(diameter: 26))
                    .help(L.t("Beacon Ayarları", "Beacon Settings"))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: max(notch.height, 30))
    }

    private func tabButton(_ tab: IslandTab) -> some View {
        Button { model.select(tab) } label: { Image(systemName: tab.symbol) }
            .buttonStyle(IslandButtonStyle(diameter: 26, filled: model.visibleTab == tab))
            .help(tab.title)
            .accessibilityLabel(tab.title)
    }

    @ViewBuilder
    private var content: some View {
        let features = model.features
        switch model.visibleTab {
        case .search: SearchTabView(model: model, search: features.search)
        case .assistant: AssistantTabView(model: model, assistant: features.assistant)
        case .music:
            if player.hasTrack {
                ExpandedPlayerView(player: player, prefs: prefs)
            } else {
                IdleView(model: model, player: player, calendar: features.calendar, weather: features.weather, prefs: prefs)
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
