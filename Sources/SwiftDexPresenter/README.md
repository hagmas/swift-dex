# SwiftDexPresenter

Giving the talk: its windows, keys and notes, and what you show for a demo. It presents a deck made with [SwiftDex](../SwiftDex/README.md).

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
```

## The windows

- **Preview** opens with the app. It has every slide in a list, and the chosen one with its notes, which you can click through.
- **Presentation** has the slides and nothing else, ready to be shared in a video call. Its title bar shows only when the pointer is near the top.
- **Console** is for you: the notes, the next slide, how long you have been talking, the time, and buttons to step and to stop.

![The preview, with a slide chosen and its notes under it](https://github.com/user-attachments/assets/b80f6f32-6201-4508-af29-3c9ede02ded3)

Press the play button in the preview, and the talk starts at the slide you chose, with the presentation and the console in place of the preview. Stop it in the console, close the presentation window or press `Escape`, and the preview comes back.

![The presentation, and the console beside it](https://github.com/user-attachments/assets/fc6a109f-7ab6-40d9-bad1-460b6988b717)

## Keys and clicks

They work in the presentation and in the console.

| | |
| --- | --- |
| `→`, or a click on the right half of the slide | Go on |
| `←`, or a click on the left half | Go back |
| `G` | Open or close the overview of every slide. Click one to go to it |
| `Escape` | Close the overview, put back a camera you moved, or else end the talk |
| `⌘1` to `⌘9` | Show or hide a demo |

While you type in something on a slide, such as a text field, the keys are its own.

![The overview opens, and another slide is chosen](https://github.com/user-attachments/assets/fdf7dda9-0561-4916-b1fd-66246db599fa)

## Demos

A demo is something live to show in the middle of a talk: a web page, a [running iOS simulator](../SwiftDexSimulator/README.md) or an [Android emulator](../SwiftDexAndroid/README.md). Say where demos come from:

```swift
import SwiftDex
import SwiftDexPresenter
import SwiftDexSimulator
import SwiftUI

@main
struct MyDemoApp: App {
    var body: some Scene {
        DeckScenes(
            deck: MyDeck(),
            demos: [
                .simulators,
                .web([
                    WebDemo("Swift", url: URL(string: "https://www.swift.org")!),
                    WebDemo("My server", url: URL(string: "http://localhost:3000")!),
                ]),
            ]
        )
    }
}
```

Then, before the talk, open **Key Bindings** with the keyboard button in the preview, and add the demos you want with **+**. Each gets a number, which you can change. They are kept for the next launch, and connected before the talk, so they are ready when you need them.

![The key bindings window](https://github.com/user-attachments/assets/5ddf8032-9828-43fb-b94a-3b7492135c84)

In the talk, `⌘` and the number show the demo, and hide it again. Another number shows another demo in its place. While one is shown, the slides stay where they are, and `Escape` does not end the talk.

**Key Bindings** also has how demos are shown: over the slides, blurred behind them, or beside them, half of the window each.

![A demo over the slides, and one beside them](https://github.com/user-attachments/assets/04464c2f-9c67-4402-bcb8-8f012148b80a)

### Web pages

A page is live: click it, scroll it and type in it. It is loaded before the talk, and stays as you left it while it is hidden.

In an app with App Sandbox, as new apps in Xcode have, turn on **Outgoing Connections (Client)** under **Signing & Capabilities**, or no page loads.

![A web page is shown and scrolled](https://github.com/user-attachments/assets/08322a60-39f2-4c69-a14c-7ab04dbf68c4)

### Demos of your own

Anything that can be drawn in SwiftUI can be a demo. Make a `Demo`, and a `DemoSource` that lists it.

```swift
@Observable
final class ClockDemo: Demo {
    let id = "clock"
    let name = "Clock"
    let detail: String? = nil
    let systemImage = "clock"

    func connect() async throws {}
    func disconnect() {}

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(context.date, format: .dateTime.hour().minute().second())
                .font(.system(size: 120))
        }
    }

    var controls: some View {
        EmptyView()
    }
}

@Observable
final class ClockSource: DemoSource {
    let name = "Clocks"
    let systemImage = "clock"
    let demos: [any Demo] = [ClockDemo()]
    let problem: String? = nil

    func refresh() async {}
}
```

![The clock over the slides](https://github.com/user-attachments/assets/e0fcc447-6774-484f-9fe8-3391c1a58211)

Pass `ClockSource()` in `demos`. `connect()` gets the demo ready before the talk, `body` is given its space, and `controls` are its buttons, placed at the bottom right. `refresh()` is called every few seconds, for a source whose demos come and go.

## Stepping a deck yourself

`DeckScenes` is not the only way. `DeckView`, in SwiftDex, draws a deck in a view of yours, and a `DeckController` moves it.

```swift
struct MyPlayer: View {
    @State private var controller = DeckController(deck: MyDeck())

    var body: some View {
        DeckView(controller: controller)
            .onTapGesture {
                controller.forward()
            }
    }
}
```
