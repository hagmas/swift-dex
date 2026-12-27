# SwiftDex

Decks, slides, and what moves in them. To give the talk, add [SwiftDexPresenter](../SwiftDexPresenter/README.md).

- [Decks](#decks)
- [Slides](#slides)
- [Views](#views)
- [Actions](#actions)
- [Actions of your own](#actions-of-your-own)
- [State in a slide](#state-in-a-slide)
- [Slides larger than the screen](#slides-larger-than-the-screen)
- [Style](#style)
- [A background for the whole deck](#a-background-for-the-whole-deck)
- [Xcode previews](#xcode-previews)

## Decks

A `Deck` has a `title`, which names its windows and the files it is exported to, and a `flow`, the order of its slides.

```swift
struct MyDeck: Deck {
    let title = "My Talk"

    var flow: some Flow {
        Opening()
            .next(chapter, transition: .push())
            .next(Closing(), transition: .dissolve())
    }

    var chapter: some Flow {
        Plan()
            .next(Result(), transition: .push())
    }
}
```

A flow can hold other flows, so a long deck can be split into chapters.

### Transitions

`next` takes the transition into the slide. There is `.push()`, `.dissolve()` and `.none`, which is what you get without one. Make your own from any SwiftUI `AnyTransition`:

```swift
extension SwiftDex.SlideTransition {
    static var grow: SwiftDex.SlideTransition {
        SwiftDex.SlideTransition(
            transition: .scale(scale: 0.8).combined(with: .opacity),
            animation: .spring(duration: 0.6)
        )
    }
}
```

The `SwiftDex.` is needed here: SwiftUI has a type called `SlideTransition` too, and without it the compiler cannot tell which one you mean.

![One slide grows in over another](https://github.com/user-attachments/assets/119ffcf1-6186-4881-9e8c-80540b9a0324)

## Slides

A `Slide` has `content`, any SwiftUI view, and can have a `background` behind it.

```swift
struct Opening: Slide {
    var content: some View {
        Text("My Talk")
            .textStyle(.title)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var background: some View {
        LinearGradient(colors: [.white, .cyan], startPoint: .top, endPoint: .bottom)
    }

    var notes: String {
        "Thank the organizers **first**."
    }
}
```

`notes` are for the presenter alone. Inline Markdown in them is drawn.

A slide is laid out at 1920 × 1080 points by default, or at the `slideSize` of the deck's [style](#style). It is scaled to fit wherever it is shown, so a size you give a view looks the same in every window. Content starts at the top left; the `frame` above puts it in the middle.

### `StandardLayoutSlide`

Most slides have a title and something under it. `StandardLayoutSlide` places them: `head` across the top, `body` below, and `auxiliary` on the right half, if there is one. All three can be left out. What does not fill its part is centered in it, unless you give it a `frame` with an `alignment`.

```swift
struct Plan: StandardLayoutSlide {
    @ViewBuilder
    var head: some View {
        "Head"
    }

    var body: some View {
        Text("Body")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .panel(.auroraBlue)
    }

    var auxiliary: some View {
        Text("Auxiliary")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .panel(.auroraRose)
    }
}
```

![The slide above, its three parts](https://github.com/user-attachments/assets/547082d6-6a10-4b47-a62e-9883b531e47f)

In a `@ViewBuilder`, a string is a `Text`, with its Markdown drawn. [`panel`](../../Examples/SwiftDexExample/Sources/Slides/Common/Style/Panel.swift) and its colors are not part of SwiftDex. They are the example deck's own, in whose style the pictures here are drawn.

## Views

These are made for slides. Any other SwiftUI view works too.

### Bullets

A list of strings, views and `Indent`s, with a `style` of `.bullet`, `.numbered`, `.lettered` or `.none`.

```swift
struct Animals: StandardLayoutSlide {
    var head: some View {
        Text("Animals")
    }

    var body: some View {
        Bullets(elementID: .bullets, style: .numbered) {
            "Cats"
            Indent {
                "Bengal"
                "Munchkin"
            }
            Label("Birds", systemImage: "bird")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        ApplyByItem(.fade, to: .bullets)
    }
}
```

![The animals come in one by one](https://github.com/user-attachments/assets/d3b31f71-4daf-49c8-9c68-91fe0433fff5)

### Code

Swift code, in the colors of an Xcode theme. It is drawn at `maxFontSize`, or smaller if it would not fit, with padding around it of two thirds of `maxFontSize`.

```swift
struct Listing: StandardLayoutSlide {
    var body: some View {
        Code(
            theme: MidnightTheme(),
            maxFontSize: 64,
            code: """
                struct Hello: View {
                    var body: some View {
                        Text("Hello")
                    }
                }
                """
        )
    }
}
```

![The listing](https://github.com/user-attachments/assets/f1a662fb-de64-4c6b-8508-82fa75e8d957)

The themes are Xcode's own: `BasicTheme`, `CivicTheme`, `ClassicDarkTheme`, `ClassicLightTheme`, `DefaultDarkTheme`, `DefaultLightTheme`, `DuskTheme`, `HighContrastDarkTheme`, `HighContrastLightTheme`, `LowKeyTheme`, `MidnightTheme`, `PresentationDarkTheme`, `PresentationLightTheme`, `PrintingTheme` and `SunsetTheme`. For code in the deck's own colors, write one:

```swift
struct PaperTheme: XcodeTheme {
    let background = Color.white
    let selection = Color.yellow.opacity(0.3)
    let plainText = Color.black
    let keyword = Color.purple
    let string = Color.red
    let type = Color.blue
    let call = Color.blue
    let number = Color.red
    let comment = Color.gray
    let property = Color.black
    let dotAccess = Color.teal
    let preprocessing = Color.black
}
```

### Flipper

Several views in one place, one at a time. `FlipByItem` goes to the next.

```swift
struct Weather: StandardLayoutSlide {
    var body: some View {
        Flipper(elementID: .flipper, transition: .opacity, animation: .linear) {
            Image(systemName: "sun.max")
            Image(systemName: "cloud")
            Image(systemName: "cloud.rain")
        }
        .font(.system(size: 400))
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        FlipByItem(.flipper)
    }
}
```

![The sun, a cloud, and rain](https://github.com/user-attachments/assets/dedace2b-e857-4d70-b9cb-6223d7587e9e)

### Video and gifs

`VideoView` rests on its first frame until `PlayVideo`, then plays on through later clicks. Hover over it for its controls. `GifView` plays a gif, over and over.

```swift
struct Clip: StandardLayoutSlide {
    var body: some View {
        VideoView(name: "cat", elementID: .video)  // cat.mp4, in the app
            .aspectRatio(16 / 9, contentMode: .fit)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        PlayVideo(.video)
    }
}
```

![A video of a cat starts to play](https://github.com/user-attachments/assets/3e7c4c0a-d76b-4264-b722-af55384ebefc)

## Actions

What changes on a click is an action. A slide lists its actions in its `actionContainer`, and each click plays the next. When there are none left, a click goes to the next slide.

An action finds its view by an `ElementID`. Wrap the view in an `Element`, or give the ID to a view that takes one, as `Bullets`, `Flipper` and `VideoView` do.

```swift
struct Result: StandardLayoutSlide {
    var body: some View {
        HStack(spacing: 80) {
            Element(.element(0)) {
                Text("Before")
                    .frame(width: 600, height: 400)
                    .panel(.auroraBlue)
            }
            Element(.after) {
                Text("After")
                    .frame(width: 600, height: 400)
                    .panel(.auroraRose)
            }
        }
        .textStyle(.title)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Apply(.fade, to: .after)
        Highlight(.dark, to: .after)
        Camera(.zoom(to: .after, ratio: 0.8))
        Camera(.reset)
    }
}

extension ElementID {
    static let after = ElementID(rawValue: "after")
}
```

| Action | What it does |
| --- | --- |
| `Apply` | Changes a view, with an `ElementTransition` |
| `ApplyByItem` | Does so to the items of `Bullets`, one a click |
| `Camera` | `.zoom(to:ratio:)` fits a view to the screen, `.pan(to:)` moves to one without zooming, `.reset` goes back |
| `Highlight` | Darkens or lightens everything but one view |
| `FlipByItem` | Goes to the next view of a `Flipper` |
| `PlayVideo` | Plays a `VideoView` |

!["After" fades in, is highlighted, and is zoomed in on](https://github.com/user-attachments/assets/61b876ce-fce2-40ab-b094-6db49d4da626)

### Element transitions

An `ElementTransition` says how a view looks `before` the action, once it is played (`current`), and `after` another has followed. `.appear` and `.fade` are there to use. Write others from what can be changed: opacity, offset, scale, rotation, blur and shadow.

```swift
extension ElementTransition {
    static let rise = ElementTransition(
        animation: .bouncy(duration: 0.8),
        before: .opacity(0).offset(y: 80)
    )

    static let checkOff = ElementTransition(
        animation: .easeOut(duration: 0.4),
        before: .identity,
        current: .opacity(0.4)
    )
}
```

A view can have several actions in a row. These bullets `rise` one by one, and are then checked off:

```swift
struct ToDo: StandardLayoutSlide {
    var head: some View {
        Text("To do")
    }

    var body: some View {
        Bullets(elementID: .bullets) {
            "Write the slides"
            "Rehearse"
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        ApplyByItem(.rise, to: .bullets)
        ApplyByItem(.checkOff, to: .bullets)
    }
}
```

![Bullets rise one by one, then are checked off](https://github.com/user-attachments/assets/27111bf1-f27f-42d1-96a4-3552b985857c)

### Together, and one after another

`&` plays actions on the same click. `then` starts an action when the one before it is done.

```swift
struct Forecast: StandardLayoutSlide {
    var body: some View {
        HStack {
            Bullets(elementID: .bullets) {
                "Saturday"
                "Sunday"
            }
            Flipper(elementID: .flipper) {
                Image(systemName: "sun.max")
                Image(systemName: "cloud.rain")
            }
        }
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        ApplyByItem(.fade, to: .bullets)
            & Apply(.fade, to: .flipper).then(FlipByItem(.flipper))
    }
}
```

## Actions of your own

A view can answer clicks in its own way. Make an `Action`, and read how far it has come with an `ActionReader`, which also says how many clicks it takes.

```swift
struct Count: Action {
    let elementID: ElementID
}

struct Countdown: View {
    let elementID: ElementID

    var body: some View {
        ActionReader(Count.self, elementID: elementID, clicks: 3) { progress in
            Text("\(3 - clicks(progress))")
                .contentTransition(.numericText())
        } animation: { _ in
            .default
        }
    }

    private func clicks(_ progress: ActionProgress<Count>) -> Int {
        switch progress {
        case .idle(let previous, _): previous == nil ? 0 : 3
        case .active(_, let step): step
        case .completed: 3
        }
    }
}

struct Launch: Slide {
    var content: some View {
        Countdown(elementID: .element(0))
            .textStyle(.title)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Count(elementID: .element(0))
    }
}
```

The view draws whatever the progress says, so going back works by itself. It is how [Loom](../Loom/README.md)'s figures grow a click at a time. The progress is:

- `.active` while there are clicks left to take, with `step` counting them from 1
- `.completed` once the last is taken, until the next click
- `.idle` the rest of the time. `previous` is the action already past, and is `nil` when none is

### Parts that move in their own ways

The `animation` of an `ActionReader` is for all it draws. A part can have another, given for the value that moves it. Here a click sets three balls off at once, each with a curve of its own:

```swift
struct Run: Action {
    let elementID: ElementID
}

struct Race: Slide {
    var content: some View {
        ActionReader(Run.self, elementID: .element(0), clicks: 1) { progress in
            let hasRun = progress.nearestAction != nil
            VStack(alignment: .leading, spacing: 60) {
                ball(hasRun, .linear(duration: 1))
                ball(hasRun, .easeInOut(duration: 1))
                ball(hasRun, .bouncy(duration: 1))
            }
        } animation: { _ in
            .default
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(160)
    }

    private func ball(_ hasRun: Bool, _ animation: Animation) -> some View {
        Circle()
            .foregroundStyle(.orange)
            .frame(width: 140, height: 140)
            .offset(x: hasRun ? 1300 : 0)
            .played(animation, value: hasRun)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Run(elementID: .element(0))
    }
}

extension View {
    /// Animates a change its own way when a click plays it, and only then.
    func played(_ animation: Animation, value: some Equatable) -> some View {
        transaction(value: value) { transaction in
            if transaction.animation != nil {
                transaction.animation = animation
            }
        }
    }
}
```

SwiftUI's `.animation(_:value:)` in place of `played` does the same going forward, but it also plays when the talk goes back a click, where everything else is put back at once.

## State in a slide

Views in a slide can be interactive and hold `@State`, as anywhere in SwiftUI. Leave what changes on a click to actions: `@State` does not follow the clicks, and starts over when the slide is come back to.

## Slides larger than the screen

Give a slide a `canvas`, and it can be larger than the screen. `Camera` moves over it.

```swift
struct Journey: Slide {
    var canvas: SlideCanvas {
        SlideCanvas(width: .points(1920 * 2))
    }

    var content: some View {
        HStack(spacing: 0) {
            Element(.element(0)) {
                Text("Here")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .panel(.auroraBlue)
                    .padding(80)
            }
            Element(.element(1)) {
                Text("There")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .panel(.auroraRose)
                    .padding(80)
            }
        }
        .textStyle(.title)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Camera(.pan(to: .element(1)))
        Camera(.reset)
    }
}
```

The width and the height are each `.slide`, as large as the screen, `.points`, or `.content`, as large as what is in it.

On such a slide you can also move the camera yourself: scroll to move, and pinch to zoom. `Escape` or the next `Camera` action puts it back. To allow it on any slide, or not at all, set `cameraControl` to `.interactive` or `.scripted`.

![The camera goes there and back](https://github.com/user-attachments/assets/f427a7d5-e229-420e-ba04-268bd072604a)

## Style

Text on slides uses a `TextStyle`: `.title`, `.titleSmall`, `.subtitle`, `.subtitleSmall`, `.body`, `.caption` or `.quate`. A title is 128 points, a subtitle 60, body text 44 and a caption 24, unless changed. A `DeckStyle` says what they look like in the whole deck, along with the color behind the slides.

```swift
struct NightStyle: DeckStyle {
    static let fontStyle: FontStyle.Type = NightFonts.self
    static let colorStyle: ColorStyle.Type = NightColors.self
}

struct NightFonts: FontStyle {
    static func overrideSize(textStyle: TextStyle) -> CGFloat? {
        textStyle == .title ? 96 : nil
    }

    static func overrideDesign(textStyle: TextStyle) -> Font.Design? {
        .rounded
    }
}

struct NightColors: ColorStyle {
    static let backgroundColor = Color.black

    static func overrideTextColor(textStyle: TextStyle) -> Color? {
        .white
    }
}
```

A text style sets the color too, so to give one text another color, write `foregroundStyle` before `textStyle`.

Return `nil` to leave a style as it is. Set `customName` in the font style to use a font of your own.

The style can also set the size of the slides:

```swift
struct ClassicStyle: DeckStyle {
    static let slideSize = CGSize(width: 1440, height: 1080)
}
```

## A background for the whole deck

A deck can draw one `background(at:)` behind every slide. It stays in place while slides change, and is told how far along the talk is.

```swift
struct NightDeck: Deck {
    let title = "Night"
    static let deckStyle: DeckStyle.Type = NightStyle.self

    func background(at position: DeckPosition) -> some View {
        Color(hue: 0.6 + position.progress * 0.3, saturation: 0.7, brightness: 0.25)
    }

    var flow: some Flow {
        Plan()
            .next(Closing(), transition: .dissolve())
    }
}

struct Closing: Slide {
    var content: some View {
        Text("Thank you")
            .textStyle(.title)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
```

`progress` goes from 0 on the first slide to 1 on the last. Slides are see-through over it, so `.push()` shows one slide through the other; a transition that also fades looks better.

A background that moves by itself should hold still when `isStaticRendering` is set in the environment, as it is for thumbnails and PDFs.

The example deck draws a [shader](../../Examples/SwiftDexExample/Sources/Slides/Common/Background/AuroraBackground.swift) there, whose colors change from the first slide to the last:

![Four slides from first to last, the background changing](https://github.com/user-attachments/assets/82ff0021-b8b4-4975-a1a4-b5fc42162b56)

## Xcode previews

`SlidePreview` shows a slide with a list of its clicks, and `DeckPreview` a whole deck.

```swift
#Preview {
    SlidePreview(slide: Plan(), deckStyle: NightStyle.self)
}
```
