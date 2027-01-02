# SwiftDex

Presentations written in SwiftUI. Slides are views, clicks are animations, and a running app can be part of the talk.

![A talk: the slides, then an iPhone Duo beside them, opened, used and closed](https://github.com/user-attachments/assets/ea4ba1ca-1461-4bd8-b5c1-63e74e4bd93a)

## What it does

### Moves a click at a time

Say what each click does, and to which view. Everything in a slide is SwiftUI, so any view can be animated.

![Bullets that come in one by one, then are checked off](https://github.com/user-attachments/assets/1046ddc1-a86c-4ec7-b6d5-6deb3ee08fe1)

### Goes past the edge of the screen

A slide can be larger than the screen, with a camera that pans over it and zooms in on a view.

![The camera pans over a wide slide, zooms in, and goes back](https://github.com/user-attachments/assets/9fc90771-75c4-4984-b50b-70d1df5afa8f)

### Draws figures

[Loom](Sources/Loom/README.md) draws nodes and the lines between them from a few lines of Swift. Give it a different figure, and it animates from one to the other. It draws sequence diagrams too.

![A figure that grows a node at a time](https://github.com/user-attachments/assets/256e391c-93d4-4810-ae25-8976454f7c93)

### Shows the real thing

Bring up a running iOS simulator, an Android emulator or a live web page with a key, over the slides or beside them, and use it in front of the audience.

![An iPhone over the slides, blurred behind it, then a Pixel in its place](https://github.com/user-attachments/assets/67f55665-f2c8-48ed-a544-6967eddb274d)

### Leaves the app

[Export](Sources/SwiftDexExport/README.md) slides to movies and gifs with their animation, or the whole deck to a PDF.

![The exporter's window](https://github.com/user-attachments/assets/110484d8-b861-415f-942a-016f7c4c2ed5)

## Requirements

- macOS 26 or later
- Xcode 27 or later (Swift 6.4)

## Ask Claude Code or Codex for a talk

Add the plugin to [Claude Code](https://code.claude.com), once:

```
/plugin install swift-dex --marketplace hagmas/swift-dex
```

Or to [Codex](https://developers.openai.com/codex), in the ChatGPT app for Mac:

1. In Plugins, choose to add a plugin marketplace.
2. Enter `hagmas/swift-dex` as its source, and leave the rest empty.
3. Install `swift-dex` from it, and start a new chat.

If you have the `codex` command, a terminal does the same:

```bash
codex plugin marketplace add hagmas/swift-dex
```

```bash
codex plugin add swift-dex@swift-dex
```

Then ask for the talk you want, in any folder:

```
/swift-dex:new-deck a five-minute introduction to Swift actors, for iOS engineers
```

In Codex, start with `$swift-dex:new-deck` instead of `/swift-dex:new-deck`, and let it run `swift` outside its sandbox when it asks: Swift cannot build in it.

It makes a folder for the talk, writes the slides, draws them to check how they look, and opens them ready to present.

## Start from the command line

The same folder, with two slides to replace with your own:

```bash
curl -fsSL https://raw.githubusercontent.com/hagmas/swift-dex/main/plugin/skills/new-deck/scripts/new-deck.sh | bash -s -- my-talk --title "My Talk"
```

```bash
cd my-talk && swift run Talk
```

It is a Swift package, with no Xcode project: write the slides in `Sources/Slides` with any editor, or open `Package.swift` in Xcode. `swift run Export` exports them. Add `--simulators` to show iOS simulators in the talk, and `--android` to show Android emulators.

## Add it to an app of your own

In Xcode, choose **File** → **Add Package Dependencies…**, and enter:

```
https://github.com/hagmas/swift-dex
```

For **Dependency Rule**, choose **Branch** and `main`.

## Getting started

Make a macOS app in Xcode, add `SwiftDex` and `SwiftDexPresenter` to it, and replace the app's code with this:

```swift
import SwiftDex
import SwiftDexPresenter
import SwiftUI

@main
struct MyApp: App {
    var body: some Scene {
        DeckScenes(deck: MyDeck())
    }
}

struct MyDeck: Deck {
    let title = "My Talk"

    var flow: some Flow {
        Hello()
            .next(Agenda(), transition: .push())
    }
}

struct Hello: Slide {
    var content: some View {
        Text("Hello, SwiftDex")
            .textStyle(.title)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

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
```

![The deck above, played](https://github.com/user-attachments/assets/90317aaa-b9a0-4595-87a7-c71a10522c76)

Run the app, and its preview window opens, with every slide in a list. Press the play button to start the talk. Click the right half of a slide or press `→` to go on, and the left half or `←` to go back.

From here:

- [SwiftDex](Sources/SwiftDex/README.md): slides, transitions, actions and styles
- [SwiftDexPresenter](Sources/SwiftDexPresenter/README.md): the talk itself, its keys, notes and demos

## Modules

Add only the ones you use.

| Module | What it is for |
| --- | --- |
| [SwiftDex](Sources/SwiftDex/README.md) | Decks, slides, and what moves in them |
| [SwiftDexPresenter](Sources/SwiftDexPresenter/README.md) | Giving the talk: its windows, keys, notes and demos, web pages included |
| [SwiftDexSimulator](Sources/SwiftDexSimulator/README.md) | Running iOS simulators, as demos in a talk |
| [SwiftDexAndroid](Sources/SwiftDexAndroid/README.md) | Running Android emulators, as demos in a talk |
| [SwiftDexExport](Sources/SwiftDexExport/README.md) | Movies, gifs and PDFs of a deck |
| [Loom](Sources/Loom/README.md) | Figures of nodes and lines, and sequence diagrams. It can be used without SwiftDex |

`SwiftDexSimulator` uses Xcode's private frameworks. An app that does not add it has none of them in it. `SwiftDexAndroid` includes [scrcpy](https://github.com/Genymobile/scrcpy)'s server, under the Apache License 2.0.

## Example deck

The slides shown on this page are in [`Examples/SwiftDexExample`](Examples/SwiftDexExample). With the plugin, ask Claude Code or Codex for SwiftDex's example deck, or in Claude Code:

```
/swift-dex:example
```

Without it:

```bash
curl -fsSL https://raw.githubusercontent.com/hagmas/swift-dex/main/plugin/skills/example/scripts/example.sh | bash
```

Either gets the deck from GitHub, builds it and opens it. In a clone of this repository, `make example` does.

## License

SwiftDex is available under the [MIT License](LICENSE).
