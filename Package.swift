// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "swift-oracles",
    platforms: [.macOS(.v14), .iOS(.v17), .tvOS(.v17), .watchOS(.v10), .visionOS(.v1)],
    products: [
        .library(name: "Oracles", targets: ["Oracles"]),
        .library(name: "OraclesXCTest", targets: ["OraclesXCTest"]),
    ],
    targets: [
        .target(name: "Oracles"),
        .target(name: "OraclesXCTest", dependencies: ["Oracles"]),
        .testTarget(name: "OraclesTests", dependencies: ["Oracles", "OraclesXCTest"]),
    ]
)
