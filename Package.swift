// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ViraMatn",
    defaultLocalization: "fa",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ViraMatnCore",
            targets: ["ViraMatnCore"]
        ),
        .library(
            name: "ViraMatnUI",
            targets: ["ViraMatnUI"]
        ),
        .executable(
            name: "ViraMatn",
            targets: ["ViraMatn"]
        )
    ],
    targets: [
        .target(
            name: "ViraMatnCore",
            path: "ViraMatn/Core",
            resources: [
                .copy("Resources/presets.json")
            ]
        ),
        .target(
            name: "ViraMatnUI",
            dependencies: ["ViraMatnCore"],
            path: "ViraMatn/Views"
        ),
        .executableTarget(
            name: "ViraMatn",
            dependencies: ["ViraMatnCore", "ViraMatnUI"],
            path: "ViraMatn/App",
            exclude: ["Info.plist", "Resources/AppIcon.icns"],
            resources: [
                .copy("Resources/Fonts")
            ]
        ),
        .testTarget(
            name: "ViraMatnTests",
            dependencies: ["ViraMatnCore"],
            path: "ViraMatn/Tests"
        )
    ]
)
