# SwiftDex
`SwiftDex` is a framework for describing presentations in SwiftUI.
1. Supports custom views like `Bullets`, `Code` and `Flipper`.
2. Supports animations with simple syntax.
3. Flexible layouts.

| Bullets + Animation | Bullets + Flipper + Animation |
| --- | --- |
| <img src="https://github.com/hagmas/swift-dex/assets/7201608/9a9ec959-10ef-4385-8783-ec0911b899cb"> | <img src="https://github.com/hagmas/swift-dex/assets/7201608/c9ecbf05-d4cf-4ebb-b229-e6ce2ea4ace6"> |

# Installation
SwiftDex needs Xcode 27 or later (Swift 6.4), and runs on macOS 26 or later.

## Xcode Package Dependency
Open `File` -> `Add Package Dependencies...` and search for this package with the URL below:
```
https://github.com/hagmas/swift-dex
```

# How to Use
To create a presentation, you need to define a `Deck` that contains multiple slides with their transition information, and `Slide`s that define the content of each slide.

## 1. Defining a Slide
Each slide can be defined as a type conforming to the `Slide` protocol.
```swift
struct Slide01: Slide {
    var content: some View { ... }

    var background: some View { ... }
}
```
> [!NOTE]
> Currently the size of the slide is fixed at 1920x1080, and a ScaleEffect is applied to fit the size of the displayed view.

### `StandardLayoutSlide`
`Slide` can only set Foreground and Background and does not contain any layout information or typical slide elements such as titles, contents, or layout information like padding. You can use these slide elements by using `StandardLayoutSlide`.
```swift
struct Slide01: StandardLayoutSlide {
    var head: some View { ... }

    var body: some View { ... }
}
```
`StandardLayoutSlide` serves as a scaffold for foreground elements, positioning them at the forefront of the `Slide`.

### Custom Views
There are custom views such as `Bullets`, `Code`, `Flipper`, etc.
- `Bullets`: A custom view for displaying text or views in a bulleted list format.
- `Code`: A view that displays code with syntax highlighting.
- `Flipper`: A view that displays multiple views split into steps.

### `Action`
`Slide` is stateless, meaning its content cannot be dynamically changed using SwiftUI's property wrappers like `@State`. However, you can make the slide content dynamic by using `Action`. For instance, adding an `Apply` action allows animations to be applied to views identified by an `elementID`.
```swift
struct Slide01: StandardLayoutSlide {
    @ViewBuilder
    var body: some View {
        "Title"
            .textStyle(.title)
            .elementID(.element(0))
    }
    
    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Apply(.fade, to: .element(0))
    }
}
```
![Apply_Sample](https://github.com/hagmas/swift-dex/assets/7201608/ec94ab50-433a-4af1-9ec8-db31fea2d39b)

It's possible to specify multiple `Action`s within a Slide. Advancing the slide (either by tapping on the left side of the slide view or pressing the left arrow key on the keyboard) triggers the actions sequentially, starting with the first one. There are several preset actions available, such as `ApplyByItem`, `Camera`, and `FlipByItem`. Additionally, custom Actions can be created using custom views.

## 2. Defining a Deck
A Deck can be defined with the slide instances and information about transitions between slides.
```swift
struct MyDeck: Deck {
    let title = "My Talk"

    var flow: some Flow {
        Slide01()
            .next(Slide02(), transition: .push())
            .next(Slide01(), transition: .matched())
    }

    static var deckStyle: DeckStyle.Type {
        CustomDeckStyle.self
    }
}
```
`title` names the windows the Deck is shown in and the files it is exported to. `Flow` is a struct for specifying the sequence of slides and transition information. You can also specify a `DeckStyle` to be applied to the entire Deck. Define a type that conforms to the `DeckStyle` protocol and set it within the Deck.

## 3. Presenting a Deck with `DeckScenes`
`DeckScenes`, in the `SwiftDexPresenter` library, opens a Deck in windows of its own, one part each. The preview window shows every slide in a list, the one chosen played a click at a time, and its notes. The play button starts the talk at that slide. **Play in a Window** closes the preview window and opens the presentation window: the slides alone, its title bar hidden until the pointer comes up to the top, ready to be shared (in a video call, say) as it is. The console window opens beside it, the presenter's own, with the slide's notes, the next slide, the time the talk has taken and the time of day, and buttons to step the talk or stop it. Either window steps the talk. The stop button, `Escape`, or closing the presentation window ends it and brings the preview window back.

For a demo, a running iOS simulator can be shown in the talk, with the `SwiftDexSimulator` library: give `DeckScenes` its `.simulators`, as below. Before the talk, open **Key Bindings** with the keyboard button of the preview window, and add it with **+**: it takes the first free number from 1 to 9, which can be changed there, and is connected to. Several can be added, and they are remembered for the next launch; one that is not running is connected to once it is. During the talk, `⌘` with its number shows it over the slides, in an iPhone, iPad or iPhone Duo drawn around its screen, another number shows another in its place, and the same number hides it again. Click and drag on its screen to use it as a finger would, with a dot showing the audience where it is touched; drag up from its bottom edge to go home. Two buttons at the bottom right go home and turn the device, and the drawn device turns with it. A Duo has three more beside them, to fold it closed, half open and open; hold the pointer over the half-open one for a slider that says how far. The slides do not move on while it is shown, and `Escape` does nothing. The same window says how it is shown: over the slides, blurred behind it, or beside them, with the slides drawn smaller in the left half and the device in the right. It needs Xcode, and reaches the simulator through Xcode's private frameworks, as Xcode's Simulator app does.
Web pages can be shown in the same way, live: give `demos` a `.web`, with a name and an address for each page, and add them under **Key Bindings** as a simulator is. A page is loaded before the talk and stays as it was left while it is hidden. Once it has been clicked in it takes every key but the demos' own.
```swift
import SwiftDexPresenter
import SwiftDexSimulator
import SwiftUI

@main
struct MyApp: App {
    var body: some Scene {
        DeckScenes(
            deck: MyDeck(),
            demos: [
                .simulators,
                .web([WebDemo("Docs", url: URL(string: "https://www.swift.org")!)]),
            ]
        )
    }
}
```
Without `demos`, there is nothing to bind the numbers to, and `SwiftDexSimulator` is needed only for `.simulators`. The slides are scaled to fit their window, keeping their aspect ratio.

A slide's notes, shown to the presenter, are its `notes`. Inline Markdown is drawn.
```swift
struct Intro: Slide {
    var notes: String {
        "Start with **why**."
    }
}
```

`DeckView`, in `SwiftDex` itself, only draws a Deck as its `DeckController` says. Use it with a controller of your own to step through a Deck by other means.

## 4. Interacting with the Screen
A slide can be clicked, in either window, to advance the scenario set in the Deck (move the slide forward, execute an action). The left half of the screen is assigned the "backward" operation, and the right half is assigned the "forward" operation. The arrow keys do the same, `G` opens and closes the overview of every slide (while the talk plays; the preview has none), and `Escape` closes it, or puts back the camera when it has been moved with the trackpad, or else, once there is neither, ends the talk. Everything of a demo is held with `⌘`, and everything else of a talk is not. No key is a command while something in the slide that is typed in, such as a text field or a web page, has the focus.

