// swift-tools-version: 6.2
import PackageDescription

/// Uygulama kodu Swift 6 dil modunda derlenir: veri yarışları derleme sırasında
/// yakalanır. Arayüz uygulaması olduğu için varsayılan yalıtım ana aktördür;
/// arka planda çalışması gereken parçalar açıkça `nonisolated` işaretlenir.
let appSettings: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "Beacon",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Otomatik güncellemeler. Sürüm sabittir; yükseltmek bilinçli bir adımdır.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .executableTarget(
            name: "Beacon",
            dependencies: [
                "BeaconObjC",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "Sources/Beacon",
            swiftSettings: appSettings,
            linkerSettings: [
                // Sparkle.framework, uygulama paketinde Contents/Frameworks altında durur.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        // Objective-C istisnalarını Swift hatasına çeviren tek yardımcı.
        .target(
            name: "BeaconObjC",
            path: "Sources/BeaconObjC"
        ),
        // Dahili ekran parlaklığını ve kulaklık pillerini okuyan, kum havuzu dışındaki
        // küçük XPC servisi. Beacon.app/Contents/XPCServices içine gömülür ve yalnızca
        // aynı ekiple imzalanmış Beacon bağlanabilir.
        .executableTarget(
            name: "BeaconBrightnessHelper",
            path: "Sources/BeaconBrightnessHelper",
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .testTarget(
            name: "BeaconTests",
            dependencies: ["Beacon"],
            path: "Tests/BeaconTests",
            // XCTestCase alt sınıfları ana aktör varsayılanıyla uyuşmaz; sınıflar tek tek @MainActor işaretli.
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
