import SwiftUI

/// Adanın biçimi: üstte ekranın kenarına yumuşakça kıvrılan ters köşeler
/// (çentikle kusursuz birleşir), altta büyük yuvarlak köşeler.
nonisolated struct IslandShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let top = min(topRadius, rect.width / 4)
        let bottom = min(bottomRadius, (rect.width - top * 2) / 2, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        // Sol üst ters kavis.
        path.addQuadCurve(to: CGPoint(x: rect.minX + top, y: rect.minY + top),
                          control: CGPoint(x: rect.minX + top, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY - bottom))
        // Sol alt köşe.
        path.addQuadCurve(to: CGPoint(x: rect.minX + top + bottom, y: rect.maxY),
                          control: CGPoint(x: rect.minX + top, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY))
        // Sağ alt köşe.
        path.addQuadCurve(to: CGPoint(x: rect.maxX - top, y: rect.maxY - bottom),
                          control: CGPoint(x: rect.maxX - top, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY + top))
        // Sağ üst ters kavis.
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                          control: CGPoint(x: rect.maxX - top, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// Adanın zemini; temaya göre siyah, buzlu cam ya da kapak rengi.
struct IslandBackground: View {
    let style: IslandStyle
    let accent: Color
    let notchHeight: CGFloat

    var body: some View {
        switch style {
        case .black:
            Design.island
        case .glass:
            ZStack(alignment: .top) {
                VisualEffect()
                Color.black.opacity(0.35)
                // Çentik bölgesi her zaman tam siyah kalır; yoksa çentik belli olur.
                LinearGradient(colors: [.black, .black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: notchHeight + 14)
            }
        case .tinted:
            ZStack {
                Design.island
                LinearGradient(colors: [.black, accent.opacity(0.32)], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

/// Karanlık buzlu cam.
private struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
