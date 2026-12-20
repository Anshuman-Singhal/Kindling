// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Kindling",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic with no AppKit, so it can be tested on its own.
        .target(name: "KindlingCore"),
        // The menu bar app itself.
        .executableTarget(name: "Kindling", dependencies: ["KindlingCore"]),
        .testTarget(name: "KindlingCoreTests", dependencies: ["KindlingCore"]),
    ]
)
