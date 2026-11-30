// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VolumeDeck",
    platforms: [.macOS("14.2")],
    targets: [
        .target(
            name: "VolumeDeckCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "VolumeDeck",
            dependencies: ["VolumeDeckCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "VolumeDeckCoreTests",
            dependencies: ["VolumeDeckCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
