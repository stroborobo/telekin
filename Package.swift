// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Telekin",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: the spec's rules and the Joy-Con decoding, no AppKit or IOKit.
        .target(name: "TelekinCore"),
        // The app shell: HID in, CGEvent out, menu bar and Settings window.
        // Swift 5 mode because the AppKit/IOKit callbacks are not Sendable-clean.
        .executableTarget(
            name: "Telekin",
            dependencies: ["TelekinCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "TelekinCoreTests", dependencies: ["TelekinCore"]),
        // The shell's own rules (the Store's notifications to the views).
        .testTarget(name: "TelekinTests", dependencies: ["Telekin", "TelekinCore"],
                    swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
