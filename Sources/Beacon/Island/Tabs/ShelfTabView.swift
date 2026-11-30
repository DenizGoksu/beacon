import SwiftUI

/// Geçici dosya rafı.
struct ShelfTabView: View {
    @ObservedObject var shelf: ShelfStore

    var body: some View {
        if shelf.items.isEmpty {
            TabPlaceholder(symbol: "tray.and.arrow.down", title: L.t("Dosyaları çentiğe sürükle", "Drag files onto the notch"),
                           detail: L.t("Rafta beklerler; Beacon kapanınca raf boşalır.", "They wait here until Beacon quits."))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(L.t("Dosyaları sürükleyip istediğin yere bırak", "Drag files out to drop them anywhere"))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.tertiaryText)
                    Spacer()
                    if shelf.canAirDrop {
                        Button { shelf.airDrop() } label: {
                            Label(L.t("AirDrop ile gönder", "Send with AirDrop"), systemImage: "dot.radiowaves.left.and.right")
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                    Button { shelf.clear() } label: { Image(systemName: "trash") }
                        .buttonStyle(IslandButtonStyle(diameter: 26))
                        .help(L.t("Rafı boşalt", "Clear shelf"))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items) { item in ShelfTile(item: item) { shelf.remove(item) } }
                    }
                    .padding(.vertical, 4)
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
            Image(nsImage: item.icon).resizable().aspectRatio(contentMode: .fit).frame(width: 56, height: 56)
            Text(item.name)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Design.secondaryText)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 84)
        }
        .padding(8)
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
