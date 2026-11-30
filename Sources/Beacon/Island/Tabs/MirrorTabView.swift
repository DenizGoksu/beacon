import SwiftUI

/// Toplantı öncesi kamera aynası.
struct MirrorTabView: View {
    @ObservedObject var mirror: CameraMirror

    var body: some View {
        Group {
            switch mirror.access {
            case .granted, .notDetermined:
                if mirror.isRunning {
                    HStack(spacing: 18) {
                        CameraPreview(session: mirror.session, cornerRadius: 16)
                            .frame(width: 220, height: 124)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Design.card))
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L.t("Görüntü yalnızca burada gösterilir, hiçbir yere kaydedilmez.", "Shown only here. Nothing is ever recorded."))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Design.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                            Button { mirror.stop() } label: { Label(L.t("Aynayı kapat", "Close mirror"), systemImage: "video.slash.fill") }
                                .buttonStyle(PillButtonStyle())
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    // Kamera yalnızca kullanıcı "Aynayı aç"a basınca açılır.
                    HStack(spacing: 22) {
                        Image(systemName: "person.crop.square")
                            .font(.system(size: 30, weight: .regular))
                            .foregroundStyle(Design.secondaryText)
                            .frame(width: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L.t("Toplantıdan önce bir bak", "Check yourself before a call"))
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Design.primaryText)
                            Text(L.t("Görüntü yalnızca burada gösterilir, hiçbir yere kaydedilmez.", "Shown only here. Nothing is ever recorded."))
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Design.secondaryText)
                            Button { mirror.requestAndStart() } label: { Label(L.t("Aynayı aç", "Open mirror"), systemImage: "video.fill") }
                                .buttonStyle(PillButtonStyle())
                                .padding(.top, 8)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 18)
                    .frame(maxHeight: .infinity)
                }
            case .unavailable:
                TabPlaceholder(symbol: "video.slash", title: L.t("Kamera bulunamadı", "No camera found"),
                               detail: L.t("Bağlı bir kamera yok ya da başka bir uygulama kullanıyor.", "No camera is connected, or another app is using it."))
            case .denied:
                TabPlaceholder(symbol: "video.slash", title: L.t("Kamera izni kapalı", "Camera access is off"),
                               detail: L.t("Sistem Ayarları'ndan Beacon'a izin verebilirsin.", "You can allow Beacon in System Settings.")) {
                    Button(L.t("Sistem Ayarları'nı aç", "Open System Settings")) { SystemSettings.open(.camera) }
                }
            }
        }
        .onDisappear { mirror.stop() }
    }
}
