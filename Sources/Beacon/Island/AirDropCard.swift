import QuickLookThumbnailing
import SwiftUI

/// AirDrop aktarımının adadaki tek parça görünümü. Üç aşamada, hiç yer
/// değiştirmeden dönüşür:
///
/// 1. **Alınıyor:** iki yanda dalgalanan AirDrop simgesi ve dolan halka.
/// 2. **İndi:** halka tamamlanıp yeşil tike döner.
/// 3. **Açık:** ada aynı genişlikte aşağı uzar; küçük resim, ad ve butonlar
///    belirir. Üstteki simge ve tik yerinde kalır.
struct AirDropActivityView: View {
    let transfer: AirDropTransfer
    let notch: CGSize
    let addToShelf: (([URL]) -> Void)?
    let dismiss: () -> Void

    private var done: Bool { transfer.phase != .receiving }
    private var expanded: Bool { transfer.phase == .expanded }

    var body: some View {
        VStack(spacing: 0) {
            ears
            if expanded {
                details
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: -14)),
                        removal: .opacity))
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Üst satır

    private var ears: some View {
        HStack(spacing: 0) {
            Image(systemName: AirDropActivityView.airDropSymbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Design.download)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !done && !Design.reduceMotion)
                .frame(width: Design.activitySideWidth)
            Spacer(minLength: notch.width)
            HStack(spacing: 6) {
                ZStack {
                    ProgressRing(fraction: done ? 1 : transfer.fraction, tint: done ? Design.charging : Design.download)
                    if done {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(.black, Design.charging)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                            .symbolEffect(.bounce, value: done)
                    }
                }
                .frame(width: 15, height: 15)
                // Alınırken "İniyor", bitince "İndi"; yazı yerinde kayarak değişir.
                Text(done ? L.t("İndi", "Done") : L.t("İniyor", "Receiving"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(done ? Design.charging : Design.primaryText)
                    .lineLimit(1)
                    .fixedSize()
                    .id(done)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
                    .frame(width: 58, height: 14, alignment: .leading)
                    .clipped()
            }
            .frame(width: Design.activitySideWidth)
        }
        .frame(height: notch.height)
    }

    // MARK: - Açılan kısım

    private var details: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ThumbnailStack(files: transfer.files)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Design.primaryText)
                        .truncationMode(.middle)
                    Text(subtitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Design.secondaryText)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Button(action: dismiss) {
                    Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold))
                }
                .buttonStyle(IslandButtonStyle(diameter: 22))
                .foregroundStyle(Design.secondaryText)
                .help(L.t("Kapat", "Dismiss"))
            }
            HStack(spacing: 6) {
                if let addToShelf {
                    Button {
                        addToShelf(transfer.files)
                        dismiss()
                    } label: {
                        Label(L.t("Rafa ekle", "Shelve"), systemImage: "tray.and.arrow.down.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                }
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting(transfer.files)
                    dismiss()
                } label: {
                    Label(L.t("Finder'da Göster", "Show in Finder"), systemImage: "folder.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                Button {
                    transfer.files.prefix(10).forEach { NSWorkspace.shared.open($0) }
                    dismiss()
                } label: {
                    Label(L.t("Aç", "Open"), systemImage: "arrow.up.forward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(tint: Design.download))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var title: String {
        transfer.files.count == 1 ? transfer.files[0].lastPathComponent : L.t("\(transfer.files.count) dosya", "\(transfer.files.count) files")
    }

    /// "AirDrop · 2,1 MB"
    private var subtitle: String {
        let bytes = transfer.files.reduce(Int64(0)) { total, url in
            total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        guard bytes > 0 else { return "AirDrop" }
        return "AirDrop · " + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// SF Symbols'deki "airdrop" eski sürümlerde yok.
    static let airDropSymbol = NSImage(systemSymbolName: "airdrop", accessibilityDescription: nil) != nil
        ? "airdrop" : "dot.radiowaves.left.and.right"
}

/// En fazla üç küçük resim; birden çoksa hafif dönük şekilde üst üste.
/// İlk belirişte yukarıdan hafifçe düşer.
private struct ThumbnailStack: View {
    let files: [URL]
    @State private var landed = false

    var body: some View {
        let shown = Array(files.prefix(3))
        ZStack {
            ForEach(Array(shown.enumerated().reversed()), id: \.offset) { index, url in
                FileThumbnail(url: url, side: 42)
                    .rotationEffect(.degrees(shown.count == 1 ? 0 : Double(index) * -8 + 4))
                    .offset(x: CGFloat(index) * 3, y: CGFloat(index) * -2)
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
            }
        }
        .scaleEffect(landed ? 1 : 0.6)
        .offset(y: landed ? 0 : -10)
        .animation(.spring(response: 0.45, dampingFraction: 0.62), value: shown.count)
        .onAppear {
            if PreviewRenderer.isRendering || Design.reduceMotion { landed = true; return }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.05)) { landed = true }
        }
    }
}

/// Dosyanın gerçek önizlemesi (fotoğraf, video, PDF…); yoksa Finder simgesi.
struct FileThumbnail: View {
    let url: URL
    let side: CGFloat
    @State private var image: NSImage?
    @State private var isPreview = false

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: isPreview ? .fill : .fit)
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: isPreview ? 9 : 0, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(isPreview ? 0.18 : 0), lineWidth: 0.5)
        )
        .onAppear {
            // Önizleme çizicisi beklemez; simge hemen konur.
            if image == nil { image = ImageTools.rasterize(NSWorkspace.shared.icon(forFile: url.path), side: side * 2) }
        }
        .task(id: url) { await loadPreview() }
    }

    @MainActor
    private func loadPreview() async {
        guard !PreviewRenderer.isRendering else { return }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: 2, representationTypes: .thumbnail)
        guard let thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            image = thumbnail.nsImage
            isPreview = true
        }
    }
}
