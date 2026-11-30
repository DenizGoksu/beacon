import SwiftUI

/// Geçici dosya rafı.
struct ShelfTabView: View {
    @ObservedObject var shelf: ShelfStore

    var body: some View {
        if shelf.items.isEmpty {
            // 0.6'daki gibi: kesik çizgili bırakma alanı.
            VStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(Design.secondaryText)
                Text(L.t("Dosyaları çentiğe sürükle", "Drag files onto the notch"))
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Design.primaryText)
                    .padding(.top, 4)
                Text(L.t("Rafta beklerler; Beacon kapanınca raf boşalır.", "They wait here until Beacon quits."))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Design.tertiaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(shelf.items) { item in ShelfTile(item: item) { shelf.remove(item) } }
                    }
                }
                HStack(spacing: 8) {
                    Text(L.t("Dosyaları sürükleyip istediğin yere bırak", "Drag files out to drop them anywhere"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Design.tertiaryText)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if shelf.canAirDrop {
                        Button { shelf.airDrop() } label: {
                            Label("AirDrop", systemImage: "dot.radiowaves.left.and.right")
                        }
                        .buttonStyle(PillButtonStyle())
                        .help(L.t("AirDrop ile gönder", "Send with AirDrop"))
                    }
                    Button { shelf.clear() } label: { Label(L.t("Temizle", "Clear"), systemImage: "xmark") }
                        .buttonStyle(PillButtonStyle())
                        .help(L.t("Rafı boşalt", "Clear shelf"))
                }
            }
        }
    }
}

private struct ShelfTile: View {
    let item: ShelfItem
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: item.icon).resizable().aspectRatio(contentMode: .fit).frame(width: 40, height: 40)
            Text(item.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Design.secondaryText)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 62)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(hovering ? Design.card : .clear))
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button(action: remove) { Image(systemName: "xmark.circle.fill").font(.system(size: 15)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Design.secondaryText)
                    .help(L.t("Raftan kaldır", "Remove from shelf"))
            }
        }
        .onHover { hovering = $0 }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .contextMenu {
            Button(L.t("Aç", "Open")) { NSWorkspace.shared.open(item.url) }
            Button(L.t("Finder'da göster", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Divider()
            Button(L.t("Raftan kaldır", "Remove from shelf"), action: remove)
        }
    }
}
