// swift-tools-version:6.4

import PackageDescription

// The example deck, in the shape `new-deck.sh` gives a deck of your own. A
// package of its own so that it can depend on the repository by path without
// the library depending on it.
let package = Package(
    name: "SwiftDexExample",
    platforms: [
        .macOS(.v26)
    ],
    dependencies: [
        .package(name: "swift-dex", path: "../..")
    ],
    targets: [
        .target(
            name: "Slides",
            dependencies: [
                .product(name: "SwiftDex", package: "swift-dex"),
                .product(name: "Loom", package: "swift-dex"),
            ],
            resources: [.process("Assets.xcassets"), .process("Resources")]
        ),
        // Presents it: swift run Talk
        .executableTarget(
            name: "Talk",
            dependencies: [
                "Slides",
                .product(name: "SwiftDexPresenter", package: "swift-dex"),
                .product(name: "SwiftDexSimulator", package: "swift-dex"),
                .product(name: "SwiftDexAndroid", package: "swift-dex"),
            ]
        ),
        // Exports it: swift run Export
        .executableTarget(
            name: "Export",
            dependencies: [
                "Slides",
                .product(name: "SwiftDexExport", package: "swift-dex"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
