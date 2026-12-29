// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JustLiftKit",
    platforms: [.iOS(.v18), .macOS(.v15)],  // macOS only so `swift test` runs on the host
    products: [
        .library(name: "JustLiftKit", targets: ["JustLiftKit"]),
        .library(name: "JustLiftUI", targets: ["JustLiftUI"]),
    ],
    targets: [
        .target(name: "JustLiftKit"),
        .target(name: "JustLiftUI", dependencies: ["JustLiftKit"]),
        .testTarget(name: "JustLiftKitTests", dependencies: ["JustLiftKit"]),
        .testTarget(name: "JustLiftUITests", dependencies: ["JustLiftUI", "JustLiftKit"]),
    ]
)
