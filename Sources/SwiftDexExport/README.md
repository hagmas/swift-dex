# SwiftDexExport

Movies, gifs and PDFs of a deck made with [SwiftDex](../SwiftDex/README.md). The gifs in SwiftDex's README are made with it.

## Making an exporter

The exporter is an app of its own, built from the same deck.

1. Add a second macOS app target to your project, and add `SwiftDex` and `SwiftDexExport` to it.
2. Add your deck and slides to the target, but not the file with your presenting app's `@main`.
3. Remove **App Sandbox** from the target, under **Signing & Capabilities**. With it, the exporter cannot write its files.
4. Make this the app:

```swift
import SwiftDex
import SwiftDexExport
import SwiftUI

@main
struct MyExporter: App {
    var body: some Scene {
        DeckExporter(deck: MyDeck())
    }
}
```

Gifs also need [gifski](https://gif.ski):

```bash
brew install gifski
```

## In its window

Run the app, and its window opens. Choose a format, tick the slides to export, and press **Export**. The slide you select is played in the middle, a click at a time.

Along the bottom are the arguments that would export the same from a script.

![The exporter's window](https://github.com/user-attachments/assets/110484d8-b861-415f-942a-016f7c4c2ed5)

## From a script

Launched with arguments, the app exports and quits. Run the executable inside the app:

```bash
MyExporter.app/Contents/MacOS/MyExporter --format gif --slide 3,5-7 --width 960
```

This makes two gifs: one of slide 3, and one that plays slides 5 to 7, with the transitions between them.

| Argument | | Default |
| --- | --- | --- |
| `--format` | `mov`, `gif` or `pdf` | `mov` |
| `--slide` | Slides, numbered from 1, and runs of them: `3,5-7`. Movies and gifs need it | Every slide, for a PDF |
| `--output` | The folder to write to | The Desktop |
| `--width` | How wide a movie or gif is, in pixels | 1920 |
| `--fps` | Frames a second, at most | 30 |
| `--lead` | Seconds before the first click | 1 |
| `--interval` | Seconds for each click | 1.5 |
| `--tail` | Seconds after the last click | 1.5 |
| `--pdf-pages` | `last`: a page a slide, with every click played. `clicks`: a page a click | `last` |

`--help` lists them too.

## Good to know

- Movies and gifs are recorded from a window, which stays in front until it is done. Leave the mouse and the keyboard alone meanwhile.
- A PDF is drawn, not recorded: its text stays sharp, and can be selected.
