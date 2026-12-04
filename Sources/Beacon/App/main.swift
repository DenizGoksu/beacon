import AppKit

// Komut satırı modları (yalnızca geliştirme için):
//   --self-test                       servisleri dener ve çıkar
//   --render-previews <klasör> [tr|en] ekran görüntüleri
//   --render-promo <dosya.mp4> [tr|en] [vertical|horizontal] [--stills 1,5.5,…]
let arguments = CommandLine.arguments
MainActor.assumeIsolated {
    if let index = arguments.firstIndex(of: "--render-previews") {
        let folder = arguments.indices.contains(index + 1) ? arguments[index + 1] : "previews"
        let turkish = arguments.dropFirst(index + 2).first != "en"
        PreviewRenderer.run(folder: URL(fileURLWithPath: folder), turkish: turkish)
        exit(0)
    }
    if let index = arguments.firstIndex(of: "--render-promo") {
        let file = arguments.indices.contains(index + 1) ? arguments[index + 1] : "promo.mp4"
        let rest = Array(arguments.dropFirst(index + 2))
        let stills = rest.firstIndex(of: "--stills").flatMap { rest.indices.contains($0 + 1) ? rest[$0 + 1] : nil }?
            .split(separator: ",").compactMap { Double($0) } ?? []
        PromoRenderer.run(output: URL(fileURLWithPath: file), turkish: !rest.contains("en"),
                          format: rest.contains("horizontal") ? .horizontal : .vertical, stills: stills)
        exit(0)
    }
    if arguments.contains("--self-test") {
        SelfTest.run()
        exit(0)
    }

    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
