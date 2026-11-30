import AppKit

/// Kapak görselinden vurgu rengi çıkarır: canlı ve çok karanlık olmayan baskın renk.
enum ColorExtractor {
    private struct Bucket {
        var score: Double = 0
        var r: Double = 0
        var g: Double = 0
        var b: Double = 0
    }

    static func accent(from image: NSImage) -> NSColor? {
        let side = 24
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)

        // Renk çarkını 12 dilime ayırıp her dilime doygunluk ve parlaklıkla puan ver.
        var buckets = [Bucket](repeating: Bucket(), count: 12)
        for i in 0..<(side * side) {
            let r = Double(pixels[i * 4]) / 255, g = Double(pixels[i * 4 + 1]) / 255, b = Double(pixels[i * 4 + 2]) / 255
            let color = NSColor(deviceRed: r, green: g, blue: b, alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            guard v > 0.2, s > 0.18 else { continue }
            let weight = Double(s) * Double(s) * Double(v)
            let index = min(11, Int(h * 12))
            buckets[index].score += weight
            buckets[index].r += r * weight
            buckets[index].g += g * weight
            buckets[index].b += b * weight
        }
        guard let best = buckets.max(by: { $0.score < $1.score }), best.score > 0.4 else { return nil }
        let color = NSColor(deviceRed: best.r / best.score, green: best.g / best.score, blue: best.b / best.score, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        return NSColor(hue: h, saturation: min(max(s, 0.45), 0.9), brightness: min(max(v, 0.7), 1), alpha: 1)
    }
}
