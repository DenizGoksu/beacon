import AppKit
import Combine
import SwiftUI

enum IslandState: Equatable {
    /// Çentikle aynı boyutta, görünmez gibi.
    case closed
    /// Müzik ya da zamanlayıcı: iki yanda küçük "kulaklar".
    case compact
    /// Ses, şarj, AirDrop… gibi kısa süreli kart.
    case activity
    /// Fare üzerine gelince açılan, sekmeli büyük ada.
    case expanded
}

/// Adanın durumu, boyutu ve sekmeleri.
final class IslandViewModel: ObservableObject {
    @Published private(set) var geometry: NotchGeometry
    @Published var isExpanded = false {
        didSet {
            guard isExpanded != oldValue else { return }
            if !isExpanded { scheduleReturnHome() }
        }
    }
    @Published private(set) var tab: IslandTab = .music
    /// Sekme geçiş animasyonunun yönü (-1 sola, 1 sağa).
    @Published private(set) var tabDirection = 0
    @Published private(set) var isDropTargeted = false
    @Published private(set) var searchFocusRequested = false
    @Published private(set) var assistantFocusRequested = false

    /// Klavye girişi gereken sekmeler (arama, notlar) için paneli anahtar pencere yap.
    var onRequestKeyboard: (() -> Void)?
    var onReleaseKeyboard: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    let player: NowPlayingService
    let activities: ActivityCenter
    let prefs: Preferences
    let features: Features

    private var autoCollapseWork: DispatchWorkItem?
    private var tabBeforeDrop: IslandTab?
    private var hoverWork: DispatchWorkItem?
    private var isHovering = false
    private var isEditing = false
    private var isFileDragging = false
    private var cancellables: Set<AnyCancellable> = []

    /// Kapalı adada müzik gösterilsin mi: yalnızca çalarken. Duraklatınca
    /// birkaç saniye bekler; şarkı geçişindeki kısa duraklamalarda ada titremesin.
    @Published private(set) var showsMusicInCompact = false
    private var musicHideWork: DispatchWorkItem?

    init(geometry: NotchGeometry, player: NowPlayingService, activities: ActivityCenter, prefs: Preferences, features: Features) {
        self.geometry = geometry
        self.player = player
        self.activities = activities
        self.prefs = prefs
        self.features = features

        // Alt nesnelerdeki değişiklikler adanın boyutunu etkiler.
        player.objectWillChange.merge(with: activities.objectWillChange, prefs.objectWillChange,
                                      features.pomodoro.objectWillChange, features.live.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        player.$isPlaying.combineLatest(player.$track)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] playing, track in self?.updateCompactMusic(playing: playing && track != nil) }
            .store(in: &cancellables)
        prefs.$homeTab.sink { [weak self] home in
            if let home, self?.isExpanded == false { self?.tab = home }
        }
        .store(in: &cancellables)
    }

    private func updateCompactMusic(playing: Bool) {
        musicHideWork?.cancel()
        if PreviewRenderer.isRendering { showsMusicInCompact = playing; return }
        if playing {
            if !showsMusicInCompact { withAnimation(Design.open) { showsMusicInCompact = true } }
            return
        }
        guard showsMusicInCompact else { return }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(Design.close) { self?.showsMusicInCompact = false }
        }
        musicHideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    func update(geometry: NotchGeometry) {
        guard geometry != self.geometry else { return }
        self.geometry = geometry
    }

    // MARK: Durum ve boyut

    var state: IslandState {
        if isExpanded { return .expanded }
        if activities.current != nil { return .activity }
        if showsMusicInCompact || showsTimerInCompact || liveActivity != nil { return .compact }
        return .closed
    }

    var liveActivity: LiveActivity? { features.live.current }

    var showsTimerInCompact: Bool {
        prefs.pomodoroEnabled && features.pomodoro.phase == .running
    }

    /// 0.6'daki gibi: 8 sekmede 595 pt, her sekme için ±44 pt.
    var expandedWidth: CGFloat {
        let width = Design.expandedWidth + CGFloat(tabs.count - 8) * 44
        return min(max(width, 460), Design.windowSize.width - 20)
    }

    /// Görünen gövde ölçüsü + iki yandaki üst kavis payı (kavisler gövdenin dışına taşar).
    func bodySize(for state: IslandState) -> CGSize {
        let body = bodyOnlySize(for: state)
        guard state != .closed else { return body }
        return CGSize(width: body.width + corners(for: state).top * 2, height: body.height)
    }

    private func bodyOnlySize(for state: IslandState) -> CGSize {
        let notch = geometry.notchSize
        switch state {
        case .closed:
            return notch
        case .compact:
            return CGSize(width: notch.width + Design.compactSideWidth * 2, height: notch.height)
        case .activity:
            guard let current = activities.current else { return notch }
            if case .airDrop(let transfer) = current {
                // Kulaklarla aynı genişlikte kalır; açılınca yalnızca aşağı uzar.
                let width = notch.width + Design.activitySideWidth * 2
                return CGSize(width: width, height: notch.height + (transfer.phase == .expanded ? Design.airDropContentHeight : 0))
            }
            if current.isTall {
                return CGSize(width: max(current.tallWidth, notch.width + 40), height: notch.height + Design.activityTallContentHeight)
            }
            return CGSize(width: notch.width + Design.activitySideWidth * 2, height: notch.height)
        case .expanded:
            return CGSize(width: expandedWidth, height: notch.height + Design.expandedContentHeight)
        }
    }

    var corners: Design.Corners { corners(for: state) }

    func corners(for state: IslandState) -> Design.Corners {
        switch state {
        case .closed: return Design.closedCorners
        case .compact: return Design.compactCorners
        case .activity: return activities.current?.isTall == true ? Design.tallActivityCorners : Design.activityCorners
        case .expanded: return Design.expandedCorners
        }
    }

    /// Farenin "adanın üzerinde" sayıldığı alan (panel koordinatlarında, sol üst köken).
    func hoverRect() -> CGRect {
        let size = bodySize(for: state)
        let margin: CGFloat = state == .expanded ? 6 : 2
        let x = (Design.windowSize.width - size.width) / 2
        return CGRect(x: x - margin, y: 0, width: size.width + margin * 2, height: size.height + margin * 2)
    }

    // MARK: Sekmeler

    /// Ayarlardaki sırayla açık sekmeler.
    var tabs: [IslandTab] { prefs.tabOrder.filter { $0.isEnabled(in: prefs) } }

    /// Seçili sekme kapatılmışsa ilk açık sekme gösterilir.
    var visibleTab: IslandTab { tabs.contains(tab) ? tab : (tabs.first ?? .music) }

    /// Yatay kayan içerikli sekmelerde iki parmak kaydırma sekme değiştirmez.
    var tabScrollsHorizontally: Bool { visibleTab == .shelf || visibleTab == .history }

    func select(_ newTab: IslandTab) {
        let list = tabs
        guard newTab != visibleTab else { return }
        if let from = list.firstIndex(of: visibleTab), let to = list.firstIndex(of: newTab) {
            tabDirection = to > from ? 1 : -1
        }
        if visibleTab == .mirror { features.mirror.stop() }
        withAnimation(Design.content) { tab = newTab }
    }

    func selectAdjacentTab(_ offset: Int) {
        let list = tabs
        guard let index = list.firstIndex(of: visibleTab) else { return }
        let target = index + offset
        guard list.indices.contains(target) else { return }
        select(list[target])
    }

    // MARK: Fare ve klavye

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        hoverWork?.cancel()
        autoCollapseWork?.cancel()
        activities.setHeld(hovering && activities.current?.isInteractive == true)
        if hovering {
            guard !isExpanded else { return }
            // Etkileşimli kartın üzerindeyken ada açılmaz; kartın düğmeleri kullanılır.
            if activities.current?.isInteractive == true { return }
            let work = DispatchWorkItem { [weak self] in self?.expand() }
            hoverWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + prefs.hoverDelay, execute: work)
        } else {
            collapseUnlessHovered(after: 0.25)
        }
    }

    func setEditing(_ editing: Bool) {
        guard editing != isEditing else { return }
        isEditing = editing
        if editing {
            autoCollapseWork?.cancel()
            onRequestKeyboard?()
        } else {
            onReleaseKeyboard?()
            if !isHovering { collapseUnlessHovered(after: 0.4) }
        }
    }

    /// Dosya sürüklenip adanın üzerine gelince: raf sekmesiyle açıl.
    func setFileDragging(_ dragging: Bool) {
        guard dragging != isFileDragging else { return }
        isFileDragging = dragging
        withAnimation(Design.content) { isDropTargeted = dragging }
        if dragging {
            showShelfForDrop()
        } else {
            if let previous = tabBeforeDrop, features.shelf.items.isEmpty { tab = previous }
            tabBeforeDrop = nil
            if !isHovering { collapseUnlessHovered(after: 0.8) }
        }
    }

    private func showShelfForDrop() {
        guard prefs.shelfEnabled else { return }
        if tabBeforeDrop == nil { tabBeforeDrop = visibleTab }
        expand()
        select(.shelf)
    }

    private func expand() {
        guard !isExpanded else { return }
        if visibleTab == .calendar { features.calendar.requestAccess() }
        withAnimation(Design.open) { isExpanded = true }
        activities.refreshHeadphoneStatusIfStale()
        if prefs.hapticsEnabled { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    }

    func collapse() {
        autoCollapseWork?.cancel()
        hoverWork?.cancel()
        guard isExpanded else { return }
        if isEditing { setEditing(false) }
        features.mirror.stop()
        withAnimation(Design.close) { isExpanded = false }
    }

    private func collapseUnlessHovered(after delay: Double) {
        autoCollapseWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isHovering, !self.isEditing, !self.isFileDragging else { return }
            self.collapse()
        }
        autoCollapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// "Beacon küçülünce" ayarı: kapandıktan kısa süre sonra seçili sekmeye dön.
    private func scheduleReturnHome() {
        guard let home = prefs.homeTab else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, !self.isExpanded, home.isEnabled(in: self.prefs) else { return }
            self.tab = home
        }
    }

    // MARK: Kısayollar

    /// ⌥ Space: aramayı aç ya da kapat.
    func beginSearch() {
        guard prefs.searchEnabled else { return }
        if isExpanded && visibleTab == .search {
            finishSearch()
            return
        }
        features.search.prepare()
        expand()
        select(.search)
        requestSearchFocus()
    }

    func finishSearch() {
        features.search.reset()
        setEditing(false)
        collapse()
    }

    func requestSearchFocus() {
        searchFocusRequested = true
        onRequestKeyboard?()
    }

    /// Arama alanı odağı aldıktan sonra isteği temizler; true dönerse odaklanılmalı.
    func consumeSearchFocus() -> Bool {
        guard searchFocusRequested else { return false }
        searchFocusRequested = false
        return true
    }

    /// Pano kısayolu: doğrudan pano geçmişiyle aç ya da kapat.
    func toggleClipboard() {
        guard prefs.historyEnabled else { return }
        if isExpanded && visibleTab == .history {
            collapse()
            return
        }
        features.clipboard.showScreenshots = false
        expand()
        select(.history)
        // Kısayolla açılınca fare uzakta olabilir; hemen kapanmasın.
        collapseUnlessHovered(after: 8)
    }

    /// Asistan kısayolu: sekmeyi aç, alanı odakla, ayar açıksa hemen dinle.
    func toggleAssistant() {
        guard prefs.assistantEnabled else { return }
        if isExpanded && visibleTab == .assistant {
            features.assistant.stopListening()
            setEditing(false)
            collapse()
            return
        }
        expand()
        select(.assistant)
        requestAssistantFocus()
        if prefs.assistantVoiceOnHotkey, features.assistant.hasKey { features.assistant.toggleListening() }
    }

    func requestAssistantFocus() {
        assistantFocusRequested = true
        onRequestKeyboard?()
    }

    func consumeAssistantFocus() -> Bool {
        guard assistantFocusRequested else { return false }
        assistantFocusRequested = false
        return true
    }

    func openSettings() {
        collapse()
        onOpenSettings?()
    }

    // MARK: Arama sonucu

    func run(_ result: SearchResult) {
        switch result.kind {
        case .app(let url):
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            finishSearch()
        case .calculation(let value):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
            finishSearch()
        case .command(let command):
            features.search.reset()
            setEditing(false)
            switch command {
            case .openTab(let target): select(target)
            case .startTimer:
                select(.timer)
                features.pomodoro.start()
            case .settings: openSettings()
            }
        case .web(let query):
            var components = URLComponents(string: "https://www.google.com/search")
            components?.queryItems = [URLQueryItem(name: "q", value: String(query.prefix(500)))]
            if let url = components?.url { NSWorkspace.shared.open(url) }
            finishSearch()
        }
    }

    // MARK: Önizleme

    /// Ekran görüntüleri ve ayarlardaki canlı önizleme için.
    func forcePreview(expanded: Bool, tab: IslandTab? = nil) {
        if let tab { self.tab = tab }
        isExpanded = expanded
    }
}
