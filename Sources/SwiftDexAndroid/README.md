# SwiftDexAndroid

Running Android emulators, as demos in a talk. It adds them to [SwiftDexPresenter](../SwiftDexPresenter/README.md).

```swift
import SwiftDex
import SwiftDexAndroid
import SwiftDexPresenter
import SwiftUI

@main
struct MyApp: App {
    var body: some Scene {
        DeckScenes(deck: MyDeck(), demos: [.android])
    }
}
```

1. Start an emulator from Android Studio, with your app in it.
2. In the preview window, open **Key Bindings** and add the emulator with **+**.
3. In the talk, press `⌘` and its number to show it, and again to hide it.

You can add several, and show one after another. An emulator that is not running yet is connected to once it is.

![A Pixel, a foldable open, and the same one closed](https://github.com/user-attachments/assets/dd3348b3-c368-46e6-812b-1e3d0577318e)

## Using it

The emulator's screen is drawn live, in a phone or a tablet with the emulator's own round corners and camera.

- **Click and drag** to touch it. A dot shows the audience where.
- **Press the Back button**, or drag in from the left or right edge, to go back.
- **Drag up from the bottom edge**, or press the Home button, to go home.
- **Press the turn button** to turn the device clockwise.

![A Pixel over the slides, scrolled, taken into a page and back, and turned](https://github.com/user-attachments/assets/93d75fa9-2ad4-4dd4-8501-0d10b165dfe9)

A device that folds as a book does, such as a Pixel Fold, is drawn folding: buttons fold it closed, half open and open, and it follows when it is folded from the emulator's own window. One that folds some other way is drawn flat, with the screen that is on.

![A foldable folded half way, closed, used on its outer screen, and opened again](https://github.com/user-attachments/assets/7029fd77-bab2-4d99-a0a1-1f8eb60fd192)

## What it needs

- **An emulator**, on the Mac that gives the talk. Phones and tablets connected by a cable are not shown.
- **`adb`**, which comes with Android Studio. It is looked for where `ANDROID_HOME` says, where Android Studio puts it, and where Homebrew does. If there is none, **Key Bindings** says how to install it:

  ```bash
  brew install --cask android-platform-tools
  ```

- **No App Sandbox**, which new apps in Xcode have: remove it under **Signing & Capabilities**. An app in it cannot run `adb`.

## scrcpy

The screen comes from the server of [scrcpy](https://github.com/Genymobile/scrcpy), which `adb` starts in the emulator. Version 5.2 of it is in this module, as scrcpy released it, under the [Apache License 2.0](Resources/scrcpy/LICENSE). There is no need to install scrcpy.

## The Android robot

The Android robot, which stands for the emulators in the key bindings window and the console, is reproduced or modified from work created and shared by Google and used according to terms described in the [Creative Commons 3.0 Attribution License](https://creativecommons.org/licenses/by/3.0/).
