// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Notch",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "Notch", targets: ["NotchApp"])],
    targets: [
        .target(name: "Adhan", path: "Vendor/Adhan/Sources"),
        .target(name: "NotchCore", dependencies: ["Adhan"]),
        .executableTarget(
            name: "NotchApp",
            dependencies: ["NotchCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"]),
    ],
    swiftLanguageModes: [.v6]
)
