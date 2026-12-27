// swift-tools-version:6.4

// Swift 6.4 is Xcode 27's, and Xcode 27 is what SwiftDex is built with: its
// SDK builds toolbars and other content with `ViewBuilder`, and its
// CoreSimulator takes a simulator's input only over DTUHID, the one way
// SwiftDexSimulator knows to touch a simulator in a talk.

import Foundation
import PackageDescription

let package = Package(
    name: "swift-dex",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "SwiftDex", targets: ["SwiftDex"]),
        .library(name: "Loom", targets: ["Loom"]),
        .library(name: "SwiftDexExport", targets: ["SwiftDexExport"]),
        .library(name: "SwiftDexPresenter", targets: ["SwiftDexPresenter"]),
        .library(name: "SwiftDexSimulator", targets: ["SwiftDexSimulator"]),
        .library(name: "SwiftDexAndroid", targets: ["SwiftDexAndroid"]),
    ],
    targets: [
        // Each module's README is beside its sources, and no part of it.
        .target(
            name: "SwiftDex",
            exclude: ["README.md"],
            // `VideoView` plays through SwiftUI's `VideoPlayer`, whose view is
            // AVKit's `AVPlayerView` underneath. Importing AVKit links only the
            // SwiftUI half, so without this an app crashes the moment a video
            // slide is shown, unable to find the class.
            linkerSettings: [.linkedFramework("AVKit")]
        ),
        .testTarget(
            name: "SwiftDexTests",
            dependencies: ["SwiftDex"]
        ),
        // Loom draws figures. It knows nothing about SwiftDex, and SwiftDex
        // knows nothing about it: the two meet only in a deck's own code, where
        // both can be imported. The compiler keeps that boundary honest.
        .target(name: "Loom", exclude: ["README.md"]),
        .testTarget(
            name: "LoomTests",
            dependencies: ["Loom"]
        ),
        // Export takes a deck out of the app that presents it: its slides
        // played by themselves and written to movies and gifs, for a README
        // or a page to show, or drawn to a PDF to hand out. It leans on SwiftDex, but SwiftDex knows nothing about it:
        // nothing of it reaches a talk.
        .target(
            name: "SwiftDexExport",
            dependencies: ["SwiftDex"],
            exclude: ["README.md"]
        ),
        .testTarget(
            name: "SwiftDexExportTests",
            dependencies: ["SwiftDexExport"]
        ),
        // The presenter gives a talk: the keys and clicks that step through
        // it, and (to come) the windows it is shown in. SwiftDex draws a deck
        // as its controller says and moves nothing by itself; what moves it
        // is here. SwiftDex knows nothing about it.
        .target(
            name: "SwiftDexPresenter",
            dependencies: ["SwiftDex"],
            exclude: ["README.md"]
        ),
        .testTarget(
            name: "SwiftDexPresenterTests",
            dependencies: ["SwiftDexPresenter"]
        ),
        // A phone or a tablet drawn around its live screen, touched, turned and
        // folded: what every kind of device shown as a demo shares. It knows
        // neither where the screen comes from nor what a touch is sent to,
        // and is no product: only the modules that do lean on it.
        .target(name: "SwiftDexDevice"),
        .testTarget(
            name: "SwiftDexDeviceTests",
            dependencies: ["SwiftDexDevice"]
        ),
        // Running simulators, as demos to show in a talk. The presenter knows
        // only that there are demos: an app that shows no simulator does not
        // import this, and has nothing of Xcode's private frameworks in it.
        .target(
            name: "SwiftDexSimulator",
            dependencies: ["SwiftDexPresenter", "SwiftDexDevice", "SimulatorBridge"],
            exclude: ["README.md"]
        ),
        .testTarget(
            name: "SwiftDexSimulatorTests",
            dependencies: ["SwiftDexSimulator", "SwiftDexDevice", "SwiftDexPresenter", "SimulatorBridge"]
        ),
        // Running Android emulators, as demos to show in a talk, through `adb`
        // and scrcpy's server, which is here as scrcpy releases it, under
        // its own license.
        .target(
            name: "SwiftDexAndroid",
            dependencies: ["SwiftDexPresenter", "SwiftDexDevice"],
            exclude: ["README.md"],
            resources: [.copy("Resources/scrcpy")]
        ),
        .testTarget(
            name: "SwiftDexAndroidTests",
            dependencies: ["SwiftDexAndroid", "SwiftDexDevice", "SwiftDexPresenter"]
        ),
        // What SwiftDexSimulator needs of Xcode's private simulator frameworks, to
        // show a running simulator in a talk: in Objective-C, which reaches
        // into another process's objects as Swift cannot, and kept to itself
        // so that nothing else leans on private API.
        .target(
            name: "SimulatorBridge",
            linkerSettings: [.linkedFramework("IOSurface"), .linkedFramework("IOKit")]
        ),
    ],
    swiftLanguageModes: [.v6]
)

// swift-format is no longer a dependency: it ships with the Swift toolchain
// (Xcode 16+) as the `swift format` subcommand.
if ProcessInfo.processInfo.environment["SWIFT_DEX_DEVELOPMENT"] != nil {
    package.dependencies.append(contentsOf: [
        .package(url: "https://github.com/apple/swift-docc-plugin", exact: "1.5.0"),
        .package(url: "https://github.com/yonaskolb/XcodeGen.git", exact: "2.46.0"),
    ])
}
