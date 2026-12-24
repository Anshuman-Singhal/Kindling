// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Kindling",
    platforms: [.macOS(.v14)],
    dependencies: [
        // On-device speech to text (Parakeet on the Neural Engine). Apache 2.0.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8"),
    ],
    targets: [
        // Pure logic with no AppKit, so it can be tested on its own.
        .target(name: "KindlingCore"),
        // Speech to text, wrapped so the app and the command line tool share it.
        .target(name: "KindlingSpeech", dependencies: [
            "KindlingCore",
            .product(name: "FluidAudio", package: "FluidAudio"),
        ]),
        // The menu bar app itself.
        .executableTarget(name: "Kindling", dependencies: ["KindlingCore", "KindlingSpeech"]),
        // Transcribes a sound file from the command line. Used by CI to check accuracy.
        .executableTarget(name: "kindling-transcribe", dependencies: ["KindlingCore", "KindlingSpeech"]),
        .testTarget(name: "KindlingCoreTests", dependencies: ["KindlingCore"]),
        // Speaks sentences with macOS `say` and runs them through the real speech model.
        .testTarget(name: "KindlingSpeechTests", dependencies: ["KindlingCore", "KindlingSpeech"]),
    ]
)
