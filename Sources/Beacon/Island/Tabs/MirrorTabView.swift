import SwiftUI

/// Toplantı öncesi kamera aynası.
struct MirrorTabView: View {
    @ObservedObject var mirror: CameraMirror

    var body: some View {
        Group {
            switch mirror.access {
            case .granted, .notDetermined:
                HStack(spacing: 18) {
                    CameraPreview(session: mirror.session, cornerRadius: 16)
                        .frame(width: 220, height: 150)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Design.card))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L.t("Toplantıdan önce bir bak", "Check yourself before a call"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Design.primaryText)
                        Text(L.t("Görüntü yalnızca burada gösterilir, hiçbir yere kaydedilmez.", "Shown only here. Nothing is ever recorded."))
                            .font(.system(size: 11))
                            .foregroundStyle(Design.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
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
        .onAppear { mirror.requestAndStart() }
        .onDisappear { mirror.stop() }
    }
}
