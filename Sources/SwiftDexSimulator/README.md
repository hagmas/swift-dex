# SwiftDexSimulator

Running iOS simulators, as demos in a talk. It adds them to [SwiftDexPresenter](../SwiftDexPresenter/README.md).

```swift
import SwiftDex
import SwiftDexPresenter
import SwiftDexSimulator
import SwiftUI

@main
struct MyApp: App {
    var body: some Scene {
        DeckScenes(deck: MyDeck(), demos: [.simulators])
    }
}
```

1. Start a simulator from Xcode, with your app in it.
2. In the preview window, open **Key Bindings** and add the simulator with **+**.
3. In the talk, press `⌘` and its number to show it, and again to hide it.

You can add several, and show one after another. A simulator that is not running yet is connected to once it is.

<!-- image S3: an iPhone, an iPad and an iPhone Duo -->

## Using it

The simulator's screen is drawn live, in an iPhone, an iPad or an iPhone Duo.

- **Click and drag** to touch it. A dot shows the audience where.
- **Drag up from the bottom edge**, or press the Home button, to go home.
- **Press the turn button** to turn the device clockwise.

<!-- gif S1: an iPad is touched and turned -->

### iPhone Duo

A Duo has three more buttons: closed, half open and open. Hold the pointer over the half-open one for a slider that says how far.

![An iPhone Duo is opened, used and closed](https://github.com/user-attachments/assets/ea4ba1ca-1461-4bd8-b5c1-63e74e4bd93a)

## What it needs

Xcode 27 or later, on the Mac that gives the talk.

It reaches simulators through Xcode's private frameworks, as there is no public way to. An update to Xcode can break it, and an app that uses it is not one for the App Store. An app that does not add this module has none of them in it.
