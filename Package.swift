// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Skyd",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.0")
    ],
    targets: [
        .executableTarget(name: "Skyd", dependencies: [
            .product(name: "Sparkle", package: "Sparkle")
        ], linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .testTarget(name: "SkydTests", dependencies: ["Skyd"])
    ],
    swiftLanguageModes: [.v5]
)
