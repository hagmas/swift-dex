# SwiftDex

Presentations written in SwiftUI. Slides are views, clicks are animations, and a running app can be part of the talk.

<!-- gif T1: from the title to the bullets, then an iPhone Duo beside the slides, opened, used and closed -->

## What it does

### Moves a click at a time

Say what each click does, and to which view. Everything in a slide is SwiftUI, so any view can be animated.

<!-- gif T2: bullets that come in one by one, then are checked off -->

### Goes past the edge of the screen

A slide can be larger than the screen, with a camera that pans over it and zooms in on a view.

<!-- gif T3: the camera pans over a wide slide, zooms in, and goes back -->

### Draws figures

[Loom](Sources/Loom/README.md) draws nodes and the lines between them from a few lines of Swift. Give it a different figure, and it animates from one to the other.

<!-- gif T4: a figure that grows a node at a time -->

### Shows the real thing

Bring up a running iOS simulator or a live web page with a key, over the slides or beside them, and use it in front of the audience.

<!-- gif T5: an iPhone over the slides, blurred behind it, touched and turned -->

### Leaves the app

[Export](Sources/SwiftDexExport/README.md) slides to movies and gifs with their animation, or the whole deck to a PDF.

<!-- image T6: the exporter's window -->

## Requirements

- macOS 26 or later
- Xcode 27 or later (Swift 6.4)

## Installation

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

<!-- gif T7: the deck above, played -->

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
| [SwiftDexExport](Sources/SwiftDexExport/README.md) | Movies, gifs and PDFs of a deck |
| [Loom](Sources/Loom/README.md) | Figures of nodes and lines. It can be used without SwiftDex |

`SwiftDexSimulator` uses Xcode's private frameworks. An app that does not add it has none of them in it.

## Example deck

The slides shown on this page are in [`Examples/SwiftDexExample`](Examples/SwiftDexExample). Open `Examples/SwiftDexExample.xcodeproj` and run the `SwiftDexExample` scheme.

## License

SwiftDex is available under the [MIT License](LICENSE).
