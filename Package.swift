// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacDigitalWellbeing",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "WattTraceCore", targets: ["WattTraceCore"]),
        .executable(name: "wellbeing", targets: ["wellbeing-cli"]),
        .executable(name: "MacDigitalWellbeing", targets: ["MacDigitalWellbeing"]),
    ],
    targets: [
        .target(
            name: "WattTraceCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreFoundation"),
                .linkedLibrary("IOReport"),
            ]
        ),
        .executableTarget(
            name: "wellbeing-cli",
            dependencies: ["WattTraceCore"]
        ),
        .executableTarget(
            name: "MacDigitalWellbeing",
            dependencies: ["WattTraceCore"],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
            ]
        ),
        .testTarget(
            name: "WattTraceCoreTests",
            dependencies: ["WattTraceCore"]
        ),
    ]
)
