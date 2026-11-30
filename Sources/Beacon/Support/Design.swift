import AppKit
import SwiftUI

/// Görsel dilin tek kaynağı: renkler, ölçüler ve animasyonlar.
enum Design {
    // MARK: Renkler

    /// Adanın kendisi; çentikle birleşmesi için saf siyah.
    static let island = Color.black
    /// Ada içindeki kartlar ve düğmeler.
    static let card = Color(white: 0.085)
    /// Kartların ince kenarı ve hap düğmelerin zemini.
    static let cardStroke = Color.white.opacity(0.07)
    static let pill = Color(white: 0.13)
    static let track = Color.white.opacity(0.16)

    static let primaryText = Color.white
    static let secondaryText = Color.white.opacity(0.62)
    static let tertiaryText = Color.white.opacity(0.4)

    /// Kapak rengi bulunamadığında kullanılan vurgu.
    static let fallbackAccent = Color(red: 0.55, green: 0.62, blue: 1.0)
    static let charging = Color(red: 0.25, green: 0.86, blue: 0.43)
    static let warning = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let download = Color(red: 0.32, green: 0.62, blue: 1.0)
    static let focus = Color(red: 1.0, green: 0.45, blue: 0.3)
    static let rest = Color(red: 0.3, green: 0.8, blue: 0.75)
    static let join = Color(red: 0.2, green: 0.78, blue: 0.35)
    static let sun = Color(red: 1.0, green: 0.78, blue: 0.25)

    // MARK: Ölçüler

    /// Adanın çizildiği şeffaf panelin boyutu. Ada bunun içinde büyüyüp küçülür.
    static let windowSize = CGSize(width: 720, height: 300)

    /// Kapalı adanın iki yanındaki "kulak" genişliği (müzik çalarken).
    static let compactSideWidth: CGFloat = 44
    /// Etkinlik kartlarında yanlardaki genişlik (ses, şarj…).
    static let activitySideWidth: CGFloat = 96
    /// Uzun kartların (kulaklık, takvim, AirDrop) genişliği.
    static let activityTallWidth: CGFloat = 380
    static let activityTallContentHeight: CGFloat = 60
    static let airDropContentHeight: CGFloat = 104

    /// Açık adanın boyutu (çentik yüksekliği hariç içerik alanı).
    static let expandedWidth: CGFloat = 595
    static let expandedContentHeight: CGFloat = 156
    /// Kenar boşluğu.
    static let inset: CGFloat = 22

    /// Ada köşeleri: üstte çentiğe yapışan küçük ters kavis, altta büyük yarıçap.
    struct Corners: Equatable {
        var top: CGFloat
        var bottom: CGFloat
    }

    static let closedCorners = Corners(top: 6, bottom: 10)
    static let compactCorners = Corners(top: 6, bottom: 11)
    static let activityCorners = Corners(top: 6, bottom: 12)
    static let tallActivityCorners = Corners(top: 8, bottom: 22)
    static let expandedCorners = Corners(top: 10, bottom: 36)

    // MARK: Hareket

    /// "Hareketi azalt" açıksa yaylanmalar yerine kısa geçişler kullanılır.
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Ada açılıp kapanırken: biraz yaylı, sakin.
    static var open: Animation {
        reduceMotion ? .easeInOut(duration: 0.18) : .spring(response: 0.42, dampingFraction: 0.8)
    }
    static var close: Animation {
        reduceMotion ? .easeInOut(duration: 0.16) : .spring(response: 0.36, dampingFraction: 0.9)
    }
    /// İçerik değişimleri (sekme, kart güncellemesi).
    static var content: Animation {
        reduceMotion ? .easeInOut(duration: 0.12) : .spring(response: 0.32, dampingFraction: 0.86)
    }
    /// Yeni bir etkinlik geldiğinde: Apple'ın adasındaki gibi hafif bir "pop".
    static var pop: Animation {
        reduceMotion ? .easeInOut(duration: 0.16) : .spring(response: 0.38, dampingFraction: 0.62)
    }
}

extension AnyTransition {
    /// Etkinlik içeriği için: hafif büyüyerek ve bulanıklıktan netleşerek gelir.
    static var pop: AnyTransition {
        if Design.reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: StretchModifier(progress: 0), identity: StretchModifier(progress: 1)),
            removal: .opacity.animation(.easeOut(duration: 0.12))
        )
    }
}

/// `pop` geçişinin ara durumu.
struct StretchModifier: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: 0.86 + 0.14 * progress, y: 0.7 + 0.3 * progress, anchor: .top)
            .blur(radius: (1 - progress) * 6)
            .opacity(Double(progress))
    }
}

extension Color {
    /// Kapak renklerinin karanlık zeminde okunur kalması için parlaklığı sınırlar.
    func readableOnDark(minBrightness: CGFloat = 0.55) -> Color {
        let ns = NSColor(self).usingColorSpace(.deviceRGB) ?? .white
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ns.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(min(s, 0.85)), brightness: Double(max(b, minBrightness)), opacity: Double(a))
    }
}
