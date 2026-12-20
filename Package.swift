// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Ember",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic with no AppKit, so it can be tested on its own.
        .target(name: "EmberCore"),
        // The menu bar app itself.
        .executableTarget(name: "Ember", dependencies: ["EmberCore"]),
        .testTarget(name: "EmberCoreTests", dependencies: ["EmberCore"]),
    ]
)
