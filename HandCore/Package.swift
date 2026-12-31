// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HandCore",
    platforms: [.macOS(.v15)],
    products: [.library(name: "HandCore", targets: ["HandCore"])],
    targets: [
        .target(name: "HandCore"),
        .testTarget(name: "HandCoreTests", dependencies: ["HandCore"]),
    ]
)
