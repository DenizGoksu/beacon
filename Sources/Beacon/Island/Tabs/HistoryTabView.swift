import SwiftUI

/// Pano geçmişi ve son ekran görüntüleri.
struct HistoryTabView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var clipboard: ClipboardHistory
    @ObservedObject var screenshots: ScreenshotFolder
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if clipboard.showScreenshots { screenshotContent } else { clipboardContent }
        }
        .onAppear {
            clipboard.refreshAccess()
            screenshots.start()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Picker("", selection: $clipboard.showScreenshots) {
                Label(L.t("Pano", "Clipboard"), systemImage: "doc.on.clipboard").tag(false)
                Label(L.t("Ekran görüntüleri", "Screenshots"), systemImage: "camera.viewfinder").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 230)
            Spacer()
            if !clipboard.showScreenshots && clipboard.isCapturing && !clipboard.items.isEmpty {
                if clipboard.stack.isEmpty {
                    Text(L.t("Tıkla, tekrar kopyalansın", "Click to copy again"))
                        .font(.system(size: 10.5)).foregroundStyle(Design.tertiaryText)
                } else {
                    Button { clipboard.copyStack() } label: {
                        Label(L.t("\(clipboard.stack.count) yazıyı kopyala", "Copy \(clipboard.stack.count) texts"),
                              systemImage: "square.stack.3d.up.fill")
                    }
                    .buttonStyle(PillButtonStyle(tint: Design.download))
                    Button { clipboard.cancelStack() } label: { Image(systemName: "xmark") }
                        .buttonStyle(IslandButtonStyle(diameter: 24))
                }
                Button { clipboard.clear() } label: { Image(systemName: "trash") }
                    .buttonStyle(IslandButtonStyle(diameter: 24))
                    .help(L.t("Sabitlenmemişleri temizle", "Clear unpinned"))
            }
            if clipboard.showScreenshots && screenshots.folder != nil {
                Button { screenshots.chooseFolder() } label: { Image(systemName: "folder") }
                    .buttonStyle(IslandButtonStyle(diameter: 24))
                    .help(L.t("Klasörü değiştir", "Change folder"))
            }
        }
    }

    // MARK: Pano

    @ViewBuilder
    private var clipboardContent: some View {
        if !clipboard.isCapturing {
            TabPlaceholder(symbol: "doc.on.clipboard", title: L.t("Kopyaladıkların burada birikir", "Everything you copy, in one place"),
                           detail: L.t("Şifre uygulamalarından kopyalananlar kaydedilmez. Geçmiş yalnızca bellekte tutulur, Beacon kapanınca silinir.",
                                       "Copies from password managers are never saved. History lives only in memory and is erased when Beacon quits.")) {
                Button(L.t("Pano geçmişini başlat", "Start clipboard history")) { clipboard.enableCapture() }
            }
        } else if clipboard.access == .ask || clipboard.access == .notDetermined, clipboard.items.isEmpty {
            TabPlaceholder(symbol: "hand.raised.fill", title: L.t("Bir izin adımı kaldı", "One permission step left"),
                           detail: L.t("Sistem Ayarları › Gizlilik ve Güvenlik › Yapıştır bölümünde Beacon için \"Her zaman izin ver\"i seç. Böylece her kopyalamada uyarı çıkmaz.",
                                       "In System Settings › Privacy & Security › Paste, set Beacon to \"Always Allow\" so you don't get an alert on every copy.")) {
                Button(L.t("Sistem Ayarları'nı aç", "Open System Settings")) { SystemSettings.open(.pasteboard) }
            }
        } else if clipboard.items.isEmpty {
            TabPlaceholder(symbol: "doc.on.clipboard", title: L.t("Henüz bir şey kopyalanmadı", "Nothing copied yet"),
                           detail: L.t("Kopyaladığın yazılar ve görseller burada görünecek.", "Text and images you copy will show up here."))
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(clipboard.items) { item in
                        ClipboardCard(item: item, stackIndex: clipboard.stack.firstIndex(of: item.id),
                                      copy: { clipboard.copy(item) },
                                      togglePin: { clipboard.togglePin(item) },
                                      toggleStack: { clipboard.toggleStack(item) },
                                      remove: { clipboard.remove(item) },
                                      exclude: excludeAction(for: item))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    /// Kopyalamanın geldiği uygulamayı hariç tutma (yalnızca o anki ön uygulama biliniyorsa).
    private func excludeAction(for item: ClipboardItem) -> (() -> Void)? {
        guard let bundleID = item.appBundleID else { return nil }
        return {
            prefs.excludeFromClipboard(bundleID)
            for other in clipboard.items where other.appBundleID == bundleID && !other.pinned { clipboard.remove(other) }
        }
    }

    // MARK: Ekran görüntüleri

    @ViewBuilder
    private var screenshotContent: some View {
        if screenshots.folder == nil {
            TabPlaceholder(symbol: "camera.viewfinder", title: L.t("Son ekran görüntülerin burada", "Your latest screenshots, here"),
                           detail: L.t("Kaydedildikleri klasörü bir kez seç. Beacon o klasörü yalnızca okur.", "Choose their folder once. Beacon only reads it.")) {
                Button(L.t("Klasörü seç", "Choose folder")) { screenshots.chooseFolder() }
            }
        } else if screenshots.screenshots.isEmpty {
            TabPlaceholder(symbol: "camera.viewfinder", title: L.t("Henüz ekran görüntüsü yok", "No screenshots yet"),
                           detail: L.t("⇧⌘3 ya da ⇧⌘4 ile aldığın görüntüler burada belirir.", "Screenshots taken with ⇧⌘3 or ⇧⌘4 appear here."))
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(screenshots.screenshots) { shot in
                        ScreenshotTile(shot: shot) { screenshots.copy(shot) }
                    }
                }
            }
        }
    }
}

/// Pano geçmişindeki tek kart.
struct ClipboardCard: View {
    let item: ClipboardItem
    let stackIndex: Int?
    let copy: () -> Void
    let togglePin: () -> Void
    let toggleStack: () -> Void
    let remove: () -> Void
    let exclude: (() -> Void)?
    @State private var hovering = false
    @State private var copied = false

    var body: some View {
        Button {
            if NSEvent.modifierFlags.contains(.command) {
                toggleStack()
            } else {
                copy()
                withAnimation(.easeOut(duration: 0.15)) { copied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { withAnimation { copied = false } }
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                preview.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack(spacing: 5) {
                    if let icon = item.appIcon { Image(nsImage: icon).resizable().frame(width: 12, height: 12) }
                    Text(item.date, style: .relative)
                        .font(.system(size: 9.5))
                        .foregroundStyle(Design.tertiaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if item.pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Design.sun) }
                }
            }
            .padding(9)
            .frame(width: 132, height: 128)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(hovering ? Design.card.opacity(1.4) : Design.card))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(stackIndex != nil ? Design.download : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if let stackIndex {
                    Text("\(stackIndex + 1)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Design.download))
                        .padding(5)
                }
            }
            .overlay {
                if copied {
                    Label(L.t("Kopyalandı", "Copied"), systemImage: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Design.charging))
                        .transition(.pop)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(L.t("Tıkla, tekrar kopyalansın · ⌘ ile tıkla: birden çok seç", "Click to copy again · ⌘-click to pick several"))
        .contextMenu {
            Button(L.t("Kopyala", "Copy"), action: copy)
            Button(item.pinned ? L.t("Sabitlemeyi kaldır", "Unpin") : L.t("Sabitle", "Pin"), action: togglePin)
            if case .text = item.content {
                Button(stackIndex == nil ? L.t("Birden çok yazıyı seçip tek seferde kopyala", "Pick several texts and copy them at once")
                                         : L.t("Seçimden çıkar", "Remove from selection"), action: toggleStack)
            }
            if let exclude, let name = item.appName {
                Divider()
                Button(L.t("\(name) uygulamasından kaydetme", "Don't save from \(name)"), action: exclude)
            }
            Divider()
            Button(L.t("Sil", "Delete"), role: .destructive, action: remove)
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch item.content {
        case .text(let text):
            Text(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
                .font(.system(size: 11))
                .foregroundStyle(Design.primaryText)
                .lineLimit(6)
        case .image(let image):
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}

private struct ScreenshotTile: View {
    let shot: Screenshot
    let copy: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let thumbnail = shot.thumbnail {
                    Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Design.card
                }
            }
            .frame(width: 150, height: 100)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(hovering ? Color.white.opacity(0.4) : .clear, lineWidth: 1.5))
            Text(shot.date, style: .relative)
                .font(.system(size: 9.5))
                .foregroundStyle(Design.tertiaryText)
        }
        .onHover { hovering = $0 }
        .onTapGesture(perform: copy)
        .onDrag { NSItemProvider(contentsOf: shot.url) ?? NSItemProvider() }
        .help(L.t("Tıkla, kopyalansın · Sürükleyip bırakabilirsin", "Click to copy · Drag to drop anywhere"))
        .contextMenu {
            Button(L.t("Kopyala", "Copy"), action: copy)
            Button(L.t("Aç", "Open")) { NSWorkspace.shared.open(shot.url) }
            Button(L.t("Finder'da göster", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([shot.url]) }
        }
    }
}
