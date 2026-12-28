// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Core",
    platforms: [.tvOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "Core", targets: ["Core"]),
        .library(name: "Feeds", targets: ["Feeds"]),
    ],
    targets: [
        .target(name: "Core"),
        // What the Mac app reads. The Apple TV app does not contain any of it.
        .target(name: "Feeds", dependencies: ["Core"]),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
        .testTarget(name: "FeedsTests", dependencies: ["Feeds"]),
    ]
)
