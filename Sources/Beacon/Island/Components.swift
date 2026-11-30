import AppKit
import SwiftUI

/// Adadaki yuvarlak simge düğmeleri (oynat, ileri, mikrofon…).
struct IslandButtonStyle: ButtonStyle {
    var diameter: CGFloat
    var filled: Bool
    /// Doluysa bu renkte düz bir daire çizilir (ör. dinlerken mikrofon).
    var fill: Color?

    init(diameter: CGFloat = 30, filled: Bool = false, fill: Color? = nil) {
        self.diameter = diameter
        self.filled = filled
        self.fill = fill
    }

    func makeBody(configuration: Configuration) -> some View {
        StyleBody(configuration: configuration, diameter: diameter, filled: filled, fill: fill)
    }

    private struct StyleBody: View {
        let configuration: Configuration
        let diameter: CGFloat
        let filled: Bool
        let fill: Color?
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: diameter * 0.42, weight: .semibold))
                .foregroundStyle(fill != nil ? Color.black : Design.primaryText)
                .frame(width: diameter, height: diameter)
                .background(
                    Circle().fill(fill ?? Color.white.opacity(filled ? 0.18 : (hovering ? 0.12 : 0)))
                )
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.88 : 1)
                .opacity(isEnabled ? 1 : 0.35)
                .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}

/// Hap biçimli metinli düğme ("Katıl", "AirDrop", "Temizle"…).
struct PillButtonStyle: ButtonStyle {
    var tint: Color?
    var fullWidth = false

    init(tint: Color? = nil, fullWidth: Bool = false) {
        self.tint = tint
        self.fullWidth = fullWidth
    }

    func makeBody(configuration: Configuration) -> some View {
        StyleBody(configuration: configuration, tint: tint, fullWidth: fullWidth)
    }

    private struct StyleBody: View {
        let configuration: Configuration
        let tint: Color?
        let fullWidth: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .labelStyle(PillLabelStyle())
                .lineLimit(1)
                .fixedSize(horizontal: !fullWidth, vertical: false)
                .foregroundStyle(Design.primaryText)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .background(Capsule().fill(tint ?? Design.pill))
                .overlay(Capsule().strokeBorder(tint == nil ? Design.cardStroke : .clear, lineWidth: 1))
                .brightness(hovering ? 0.06 : 0)
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .animation(.spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }
    }
}

/// Hap düğmede simge ile yazı arası.
private struct PillLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon
            configuration.title
        }
    }
}

/// Başlık satırındaki kısayol rozeti ("⌥ Boşluk").
struct HotkeyBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Design.secondaryText)
            .padding(.horizontal, 8)
            .frame(height: 21)
            .background(Capsule().fill(Design.card))
    }
}

/// Dairesel ilerleme halkası.
struct ProgressRing: View {
    let fraction: Double
    var tint: Color = Design.primaryText
    var diameter: CGFloat = 15
    var lineWidth: CGFloat = 2.5

    var body: some View {
        ZStack {
            Circle().stroke(Design.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, fraction.clamped(to: 0...1)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Design.content, value: fraction)
        }
        .frame(width: diameter, height: diameter)
    }
}

/// Müzik çalarken zıplayan çubuklar.
struct Waveform: View {
    let color: Color
    let isPlaying: Bool
    var barCount = 4
    var maxHeight: CGFloat = 14
    var barWidth: CGFloat = 2.5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !isPlaying || Design.reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: barWidth * 0.9) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule()
                        .fill(color)
                        .frame(width: barWidth, height: height(index: index, time: t))
                }
            }
            .frame(height: maxHeight)
        }
        .animation(.easeOut(duration: 0.3), value: isPlaying)
    }

    private func height(index: Int, time: TimeInterval) -> CGFloat {
        guard isPlaying, !Design.reduceMotion else { return maxHeight * 0.25 }
        let phase = Double(index) * 1.7
        let wave = (sin(time * (5.2 + Double(index) * 0.9) + phase) + sin(time * 2.3 + phase * 1.3)) / 4 + 0.5
        return maxHeight * CGFloat(0.25 + 0.75 * wave)
    }
}

/// Kapak görseli; yoksa uygulama simgesi ya da nota.
struct ArtworkView: View {
    let image: NSImage?
    var size: CGFloat = 24
    var cornerRadius: CGFloat = 6
    var dimmed = false

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Design.card
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(Design.secondaryText)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .saturation(dimmed ? 0.3 : 1)
        .opacity(dimmed ? 0.7 : 1)
    }
}

/// Şarkı ilerleme çubuğu; tıklayarak ya da sürükleyerek konum değiştirilir.
struct PlaybackProgress: View {
    let duration: Double
    let position: Double
    let accent: Color
    let onSeek: (Double) -> Void

    @State private var scrubFraction: Double?
    @State private var isHovering = false

    var body: some View {
        let fraction = scrubFraction ?? (duration > 0 ? position / duration : 0)
        HStack(spacing: 14) {
            Text(Self.format(scrubFraction.map { $0 * duration } ?? position))
                .frame(width: 40, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Design.track)
                    Capsule().fill(accent).frame(width: max(0, proxy.size.width * fraction.clamped(to: 0...1)))
                }
                .frame(height: isHovering || scrubFraction != nil ? 6 : 4)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in scrubFraction = (value.location.x / max(1, proxy.size.width)).clamped(to: 0...1) }
                        .onEnded { value in
                            let target = (value.location.x / max(1, proxy.size.width)).clamped(to: 0...1)
                            onSeek(target * duration)
                            scrubFraction = nil
                        }
                )
                .animation(.easeOut(duration: 0.15), value: isHovering)
            }
            .frame(height: 12)
            .onHover { isHovering = $0 }
            Text("-" + Self.format(max(0, duration - (scrubFraction.map { $0 * duration } ?? position))))
                .frame(width: 40, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .semibold).monospacedDigit())
        .foregroundStyle(Design.secondaryText)
        .disabled(duration <= 0)
    }

    static func format(_ seconds: Double) -> String {
        let total = Int(max(0, seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Henüz içerik olmayan ya da izin gereken sekmelerde ortalanmış açıklama.
struct TabPlaceholder<Actions: View>: View {
    let symbol: String
    let title: String
    let detail: String
    @ViewBuilder var actions: () -> Actions

    init(symbol: String, title: String, detail: String, @ViewBuilder actions: @escaping () -> Actions) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.actions = actions
    }

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Design.secondaryText)
                .padding(.bottom, 2)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Design.primaryText)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(Design.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 360)
            actions()
                .buttonStyle(PillButtonStyle())
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension TabPlaceholder where Actions == EmptyView {
    init(symbol: String, title: String, detail: String) {
        self.init(symbol: symbol, title: title, detail: detail) { EmptyView() }
    }
}

/// Toplantıya katıl düğmesi.
struct JoinButton: View {
    let url: URL
    var action: (() -> Void)?

    var body: some View {
        Button {
            guard MeetingLink.isAllowed(url) else { return }
            NSWorkspace.shared.open(url)
            action?()
        } label: {
            Label(L.t("Katıl", "Join"), systemImage: "video.fill")
                .fixedSize()
        }
        .buttonStyle(PillButtonStyle(tint: Design.join))
        .layoutPriority(2)
    }
}

/// Yanıp sönen küçük nokta (kayıt/canlı göstergesi).
struct PulsingDot: View {
    let color: Color
    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .opacity(on ? 1 : 0.35)
            .onAppear {
                guard !Design.reduceMotion else { on = true; return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

/// Kartlardaki yuvarlak simge kutusu.
struct CardIcon: View {
    let symbol: String
    var tint: Color = Design.primaryText
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Circle().fill(tint.opacity(0.15)))
    }
}

/// Pil halkası (kulaklık sol/sağ/kutu). Seviye bilinmiyorsa soluk halka ve "–".
struct BatteryRing: View {
    let level: Int?
    let label: String
    var diameter: CGFloat = 29

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().stroke(Design.track, lineWidth: 3.5)
                if let level {
                    Circle()
                        .trim(from: 0, to: CGFloat(level) / 100)
                        .stroke(level <= 20 ? Design.warning : Design.charging,
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(level.map { "\($0)" } ?? "–")
                    .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(level == nil ? Design.tertiaryText : Design.primaryText)
            }
            .frame(width: diameter, height: diameter)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Design.tertiaryText)
        }
    }

    struct Chip: Hashable {
        let label: String
        let level: Int?
    }

    /// AirPods için her zaman Sol · Sağ · Kutu; diğer kulaklıklar için tek değer.
    static func chips(for battery: HeadphoneBatteryLevels, kind: HeadphoneKind) -> [Chip] {
        if kind.hasBuds || battery.left != nil || battery.right != nil {
            return [Chip(label: L.t("Sol", "L"), level: battery.left),
                    Chip(label: L.t("Sağ", "R"), level: battery.right),
                    Chip(label: L.t("Kutu", "Case"), level: battery.caseLevel)]
        }
        if let single = battery.single { return [Chip(label: L.t("Pil", "Battery"), level: single)] }
        return []
    }
}

/// Boşta ekranında, hava durumunun altında tek satır kulaklık özeti:
/// "AirPods Pro · ◔ %80 · kutu ◔ %64". İki kulaklık birbirine yakınsa tek değer gösterilir.
struct HeadphoneSummary: View {
    let status: HeadphoneStatus

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: status.kind.symbol)
                .foregroundStyle(Design.primaryText)
                .frame(width: 20)
            Text(status.name)
                .foregroundStyle(Design.secondaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(-1)
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                Text("·").foregroundStyle(Design.tertiaryText)
                if let label = part.label {
                    Text(label).foregroundStyle(Design.tertiaryText)
                }
                ProgressRing(fraction: Double(part.level) / 100, tint: Self.tint(part.level), diameter: 11, lineWidth: 2)
                Text(part.text).foregroundStyle(Design.primaryText).monospacedDigit()
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .help(helpText)
    }

    private struct Part { let label: String?; let level: Int; let text: String }

    private var parts: [Part] {
        let b = status.battery
        var result: [Part] = []
        switch (b.left, b.right) {
        case let (l?, r?) where abs(l - r) <= 5:
            result.append(Part(label: nil, level: min(l, r), text: Self.percent(min(l, r))))
        case let (l?, r?):
            result.append(Part(label: nil, level: min(l, r), text: L.t("%\(l) / %\(r)", "\(l)% / \(r)%")))
        case let (l?, nil):
            result.append(Part(label: L.t("sol", "left"), level: l, text: Self.percent(l)))
        case let (nil, r?):
            result.append(Part(label: L.t("sağ", "right"), level: r, text: Self.percent(r)))
        case (nil, nil):
            if let single = b.single { result.append(Part(label: nil, level: single, text: Self.percent(single))) }
        }
        if let c = b.caseLevel { result.append(Part(label: L.t("kutu", "case"), level: c, text: Self.percent(c))) }
        return result
    }

    private var helpText: String {
        BatteryRing.chips(for: status.battery, kind: status.kind)
            .map { "\($0.label): \($0.level.map(Self.percent) ?? "–")" }
            .joined(separator: " · ")
    }

    static func percent(_ value: Int) -> String { L.t("%\(value)", "\(value)%") }
    static func tint(_ level: Int) -> Color { level <= 20 ? Design.warning : Design.charging }
}

/// Pil simgesi (şarj kartı).
struct BatteryGlyph: View {
    let level: Int
    let charging: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .stroke(Design.secondaryText, lineWidth: 1.2)
                .frame(width: 25, height: 12)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: max(2, 21 * CGFloat(level) / 100), height: 8)
                .padding(.leading, 2)
            if charging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 25)
            }
        }
        .overlay(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 1).fill(Design.secondaryText).frame(width: 1.6, height: 4).offset(x: 2.6)
        }
    }

    private var color: Color {
        if charging { return Design.charging }
        return level <= 20 ? Design.warning : Design.primaryText
    }
}
