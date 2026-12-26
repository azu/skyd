// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Skyd",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(name: "Skyd"),
        .testTarget(name: "SkydTests", dependencies: ["Skyd"])
    ],
    swiftLanguageModes: [.v5]
)
