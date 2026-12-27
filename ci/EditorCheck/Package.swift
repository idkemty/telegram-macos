// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EditorCheck",
    platforms: [.macOS(.v10_13)],
    dependencies: ["Loom", "PlatformMac", "PlatformServices"].map { .package(name: $0, path: "../" + $0) },
    targets: [
        .target(name: "EditorCheck", dependencies: [
            .product(name: "LoomCore", package: "Loom"), .product(name: "LoomUI", package: "Loom"),
            .product(name: "PlatformMac", package: "PlatformMac"), .product(name: "PlatformServices", package: "PlatformServices"),
        ]),
        .testTarget(name: "EditorCheckTests", dependencies: ["EditorCheck"]),
    ]
)
