#!/bin/bash
# Makes a deck of its own to write slides in: a Swift package with the slides,
# an app that presents them and one that exports them. No Xcode project.
#
#   new-deck.sh ~/Talks/my-talk --title "My Talk" --simulators

set -euo pipefail

usage() {
    cat <<'USAGE'
Makes a new SwiftDex deck.

  new-deck.sh <folder> [options]

  --title <title>       The talk's title (default: the folder's name)
  --simulators          Lets the talk show running iOS simulators
  --android             Lets the talk show running Android emulators
  --swift-dex <folder>  Uses a copy of swift-dex on this Mac, not GitHub's
USAGE
}

fail() {
    echo "new-deck.sh: $1" >&2
    exit 1
}

folder=""
title=""
simulators=false
android=false
local_copy=""
while [ $# -gt 0 ]; do
    case "$1" in
        --help | -h)
            usage
            exit 0
            ;;
        --title)
            [ $# -gt 1 ] || fail "--title needs a value"
            title="$2"
            shift
            ;;
        --swift-dex)
            [ $# -gt 1 ] || fail "--swift-dex needs a value"
            local_copy="$2"
            shift
            ;;
        --simulators) simulators=true ;;
        --android) android=true ;;
        -*) fail "there is no option $1" ;;
        *)
            [ -z "$folder" ] || fail "only one folder can be given; quote a name with spaces"
            folder="$1"
            ;;
    esac
    shift
done

if [ -z "$folder" ]; then
    usage >&2
    exit 1
fi
if [ -e "$folder" ] && [ -n "$(ls -A "$folder" 2>/dev/null || echo file)" ]; then
    fail "$folder is already there, and not empty"
fi

# Swift cannot build in a folder whose path has one of these.
case "$PWD/$folder" in
    *[:\"\\]*) fail "the folder's path cannot have a colon, a double quote or a backslash; --title can" ;;
esac

name="$(basename "$folder")"
title="${title:-$name}"
case "$title" in
    *$'\n'*) fail "a title is one line" ;;
esac
# As it is written between quotes in Swift.
quoted="${title//\\/\\\\}"
quoted="${quoted//\"/\\\"}"
# As the exporter names its files.
file="${title//[:\/]/-}"

if [ -n "$local_copy" ]; then
    [ -f "$local_copy/Package.swift" ] || fail "there is no package in $local_copy"
    local_copy="$(cd "$local_copy" && pwd)"
    package="$(basename "$local_copy")"
    dependency=".package(path: \"$local_copy\")"
    source="$local_copy"
else
    package="swift-dex"
    dependency='.package(url: "https://github.com/hagmas/swift-dex", branch: "main")'
    source=".build/checkouts/swift-dex"
fi

demo_products=""
imports="import SwiftDexPresenter"
sources=""
# In the order of their names, as imports are.
if $android; then
    demo_products="
                .product(name: \"SwiftDexAndroid\", package: \"$package\"),"
    imports="import SwiftDexAndroid
$imports"
fi
if $simulators; then
    demo_products="$demo_products
                .product(name: \"SwiftDexSimulator\", package: \"$package\"),"
    imports="$imports
import SwiftDexSimulator"
    sources=".simulators"
fi
if $android; then
    sources="${sources:+$sources, }.android"
fi
demos="${sources:+, demos: [$sources]}"

mkdir -p "$folder/Sources/Slides/Resources" "$folder/Sources/Talk" "$folder/Sources/Export" "$folder/Scripts"
cd "$folder"

cat > Package.swift <<SWIFT
// swift-tools-version:6.4

import PackageDescription

let package = Package(
    name: "Deck",
    platforms: [
        .macOS(.v26)
    ],
    dependencies: [
        $dependency
    ],
    targets: [
        // The deck: everything there is to write is here.
        .target(
            name: "Slides",
            dependencies: [
                .product(name: "SwiftDex", package: "$package"),
                .product(name: "Loom", package: "$package"),
            ],
            resources: [.process("Resources")]
        ),
        // Presents it: swift run Talk
        .executableTarget(
            name: "Talk",
            dependencies: [
                "Slides",
                .product(name: "SwiftDexPresenter", package: "$package"),$demo_products
            ]
        ),
        // Exports it: swift run Export
        .executableTarget(
            name: "Export",
            dependencies: [
                "Slides",
                .product(name: "SwiftDexExport", package: "$package"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
SWIFT

cat > Sources/Talk/TalkApp.swift <<SWIFT
import Slides
$imports
import SwiftUI

@main
struct TalkApp: App {
    var body: some Scene {
        DeckScenes(deck: MyDeck()$demos)
    }
}
SWIFT

cat > Sources/Export/ExportApp.swift <<'SWIFT'
import Slides
import SwiftDexExport
import SwiftUI

@main
struct ExportApp: App {
    var body: some Scene {
        DeckExporter(deck: MyDeck())
    }
}
SWIFT

cat > Sources/Slides/MyDeck.swift <<SWIFT
import SwiftDex
import SwiftUI

public struct MyDeck: Deck {
    public static let deckStyle: DeckStyle.Type = MyDeckStyle.self

    public let title = "$quoted"

    public init() {}

    public var flow: some Flow {
        TitleSlide(title: title)
            .next(Agenda(), transition: .push())
    }
}
SWIFT

cat > Sources/Slides/MyDeckStyle.swift <<'SWIFT'
import SwiftDex
import SwiftUI

/// Light words on the dark.
struct MyDeckStyle: DeckStyle {
    static let fontStyle: FontStyle.Type = MyFontStyle.self
    static let colorStyle: ColorStyle.Type = MyColorStyle.self
}

private struct MyFontStyle: FontStyle {
    /// In points, on a slide 1920 wide.
    static func overrideSize(textStyle: TextStyle) -> CGFloat? {
        switch textStyle {
        case .title: 112
        case .subtitle: 60
        case .body: 44
        case .caption: 32
        default: nil
        }
    }

    static func overrideWeight(textStyle: TextStyle) -> Font.Weight? {
        textStyle == .title ? .semibold : nil
    }
}

private struct MyColorStyle: ColorStyle {
    static let backgroundColor = Color(red: 0.05, green: 0.06, blue: 0.09)

    static func overrideTextColor(textStyle: TextStyle) -> Color? {
        textStyle == .body ? .white.opacity(0.82) : .white
    }
}
SWIFT

cat > Sources/Slides/TitleSlide.swift <<'SWIFT'
import SwiftDex
import SwiftUI

struct TitleSlide: Slide {
    let title: String

    var content: some View {
        Text(title)
            .textStyle(.title)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
SWIFT

cat > Sources/Slides/Agenda.swift <<'SWIFT'
import SwiftDex
import SwiftUI

struct Agenda: StandardLayoutSlide {
    @ViewBuilder
    var head: some View {
        "Agenda"
    }

    var body: some View {
        Bullets(elementID: .bullets) {
            "Slides are SwiftUI views"
            "Each click plays the next **action**"
            "Notes are for you alone"
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        ApplyByItem(.fade, to: .bullets)
    }

    var notes: String {
        "Say hello **first**."
    }
}
SWIFT

# Git and SwiftPM both pass over an empty folder.
cat > Sources/Slides/Resources/README.md <<'MD'
Images and videos for the slides go here. AGENTS.md says how a slide shows one.
MD

cat > Scripts/frames.swift <<'SWIFT'
// Lays the frames of a movie out in images beside it, to look at how things
// move. Each image has 20 frames, a tenth of a second apart, read as words are:
//
//   swift Scripts/frames.swift "out/My Talk slide 3.mov"

import AVFoundation
import AppKit

guard CommandLine.arguments.count > 1 else {
    print("Give a movie to draw")
    exit(1)
}
let movie = URL(filePath: CommandLine.arguments[1])
let folder = movie.deletingPathExtension()
let asset = AVURLAsset(url: movie)
let duration = try await asset.load(.duration).seconds
let generator = AVAssetImageGenerator(asset: asset)
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero
generator.maximumSize = CGSize(width: 480, height: 480)

var frames: [CGImage] = []
for index in 0..<Int(duration * 10) {
    // In the middle of each tenth: a movie has no picture before its first
    // frame, which can be a little after its start.
    let time = CMTime(value: CMTimeValue(index * 2 + 1), timescale: 20)
    if let frame = try? await generator.image(at: time).image {
        frames.append(frame)
    }
}
try? FileManager.default.removeItem(at: folder)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for start in stride(from: 0, to: frames.count, by: 20) {
    let (width, height) = (frames[0].width + 8, frames[0].height + 8)
    let sheet = CGContext(
        data: nil,
        width: width * 4,
        height: height * 5,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    for (place, frame) in frames[start..<min(start + 20, frames.count)].enumerated() {
        let origin = CGPoint(x: place % 4 * width, y: (4 - place / 4) * height)
        sheet.draw(frame, in: CGRect(origin: origin, size: CGSize(width: frame.width, height: frame.height)))
    }
    let file = folder.appending(path: String(format: "from %04.1fs.png", Double(start) / 10))
    try NSBitmapImageRep(cgImage: sheet.makeImage()!).representation(using: .png, properties: [:])?.write(to: file)
    print(file.path)
}
SWIFT

cat > Scripts/pages.swift <<'SWIFT'
// Draws each page of a PDF to an image beside it, to be looked at:
//
//   swift Scripts/pages.swift "out/My Talk.pdf"

import AppKit
import PDFKit

guard CommandLine.arguments.count > 1, let pdf = PDFDocument(url: URL(filePath: CommandLine.arguments[1])) else {
    print("Give a PDF to draw")
    exit(1)
}
let folder = URL(filePath: CommandLine.arguments[1]).deletingPathExtension()
try? FileManager.default.removeItem(at: folder)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for index in 0..<pdf.pageCount {
    let image = pdf.page(at: index)?.thumbnail(of: CGSize(width: 1280, height: 1280), for: .mediaBox)
    guard let data = image?.tiffRepresentation else { continue }
    let file = folder.appending(path: String(format: "%02d.png", index + 1))
    try NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:])?.write(to: file)
    print(file.path)
}
SWIFT

cat > .gitignore <<'IGNORE'
.DS_Store
.build/
.swiftpm/
out/
IGNORE

# What Codex and others read; Claude Code reads it through CLAUDE.md.
echo '@AGENTS.md' > CLAUDE.md
cat > AGENTS.md <<MD
# $title

A talk made with [SwiftDex](https://github.com/hagmas/swift-dex): slides written in SwiftUI. It is a Swift package, with no Xcode project.

## Commands

They write to caches outside this folder and open windows, so in a sandbox they fail: ask to run them outside it.

- \`swift run Talk\`: open the deck to look through it and present it. It runs until it is quit, so run it in the background
- \`swift run Export\`: open the exporter's window, to choose what to export and how. It too runs until it is quit
- \`swift run Export --format pdf --output out\`: draw every slide to a PDF, a page a slide, with every click played. \`--pdf-pages clicks\` draws a page a click. Both write the same file
- \`swift Scripts/pages.swift "out/$file.pdf"\`: draw the PDF's pages to images, to look at them
- \`swift run Export --format gif --slide 3 --width 960 --output out\`: record slide 3 (from 1) to a gif, which needs gifski, or with \`--format mov\` to a movie. It records a window: the mouse and the keyboard are left alone until it is done
- \`swift Scripts/frames.swift "out/$file slide 3.mov"\`: lay the movie's frames out in images, a tenth of a second apart, to look at how things move

## Where things are

- \`Sources/Slides/\`: the deck, a file a slide. \`MyDeck.swift\` has their order and the transitions between them, \`MyDeckStyle.swift\` the fonts and colors
- \`Sources/Slides/Resources/\`: images and videos
- \`Sources/Talk/\`, \`Sources/Export/\`: the two apps. They seldom need a change

## Adding an image or a video

Put the file in \`Sources/Slides/Resources/\`: the next build takes it in, with nothing to register. A slide shows it from \`Bundle.module\`:

- An image, \`photo.png\`: \`Image(nsImage: Bundle.module.image(forResource: "photo")!)\`. Not \`Image("photo", bundle: .module)\`, which looks only in asset catalogs, as the example deck has, and here draws nothing, without an error
- A gif, \`clip.gif\`: \`GifView(name: "clip", bundle: .module)\`
- A video, \`clip.mp4\`: \`VideoView(name: "clip", bundle: .module, elementID: .clip)\`
- Any other file: \`Bundle.module.url(forResource: "data", withExtension: "json")\`

## SwiftDex's documentation

It comes with the package, in the version this deck uses, once \`swift build\` has run. Read what a slide needs before writing it:

- \`$source/Sources/SwiftDex/README.md\`: slides, layouts, bullets, code, transitions, actions, cameras, styles
- \`$source/Sources/Loom/README.md\`: figures of nodes and lines
- \`$source/Sources/SwiftDexPresenter/README.md\`: the talk, its keys, web pages and other demos
- \`$source/Examples/SwiftDexExample/Sources/Slides/\`: a whole deck to take from

## After changing slides

Draw the PDF, then its pages to images, and look at every page changed: words cut off, too much on a slide, text too small, things out of line. A slide is 1920 × 1080 points. Fix what is off before saying it is done.
MD

echo "Made \"$title\" in $PWD"
echo "Present it with: cd \"$PWD\" && swift run Talk"
