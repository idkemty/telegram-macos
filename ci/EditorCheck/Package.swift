// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EditorCheck",
    platforms: [.macOS(.v10_15)],
    dependencies: ["Loom", "PlatformMac", "PlatformServices", "Strings"].map { .package(name: $0, path: "../" + $0) },
    targets: [
        .target(name: "EditorCheck", dependencies: [
            .product(name: "LoomCore", package: "Loom"), .product(name: "LoomUI", package: "Loom"),
            .product(name: "PlatformMac", package: "PlatformMac"), .product(name: "PlatformTextMac", package: "PlatformMac"), .product(name: "Strings", package: "Strings"), .product(name: "PlatformServices", package: "PlatformServices"),
        ]),
        .testTarget(name: "EditorCheckTests", dependencies: ["EditorCheck"], swiftSettings: Context.environment["HAS_IS_DARK"] == "1" ? [.define("HAS_IS_DARK")] : []),
    ]
)
