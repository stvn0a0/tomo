// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "Tomo",
    platforms: [.macOS(.v13)],
    targets: [
        // The timer itself: plain data and rules, no windows. This is the part with unit tests.
        .target(name: "TomoCore"),
        // The Mac app: menu bar item, floating timer, banners.
        .executableTarget(name: "Tomo", dependencies: ["TomoCore"]),
        .testTarget(name: "TomoCoreTests", dependencies: ["TomoCore"]),
        .testTarget(name: "TomoTests", dependencies: ["Tomo", "TomoCore"]),
    ]
)
