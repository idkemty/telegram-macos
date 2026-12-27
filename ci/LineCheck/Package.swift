// swift-tools-version:5.9
import PackageDescription

let package = Package(name: "LineCheck", platforms: [.macOS(.v10_13)], targets: [.target(name: "LineCheck"), .testTarget(name: "LineCheckTests", dependencies: ["LineCheck"])])
