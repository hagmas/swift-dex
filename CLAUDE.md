# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

SwiftDex is a Swift Package Manager library for creating presentations in SwiftUI. It provides a declarative API for building slide-based presentations with animations, transitions, and custom views.

## Development Commands

### Testing
- `./scripts/test.sh` - Run the test suite using xcodebuild. This is the only working test command: `swift test` fails with `no such module 'XCTest'`, since XCTest ships with Xcode rather than the standalone toolchain. It requires `xcode-select` to point at Xcode, not CommandLineTools.

### Code Quality
- `make lint` - Check code formatting with swift-format
- `make format` - Auto-format code with swift-format
- `swift build` - Build the library
- `SWIFT_DEX_DEVELOPMENT=1 swift build -c release` - Build with development dependencies

### Example Project
- `make proj` - Generate Xcode project for the example app using XcodeGen
- The example project is in `Examples/SwiftDexExample.xcodeproj`

### Loom Lab
- `make lab` - Open Loom's workbench (`Examples/LoomLab`, a package of its own): a figure played through its steps, with a meter for late frames
- `make lab ARGS=--autoplay` - Play every way of appearing, print what the meter saw, and quit. Use it to check a change to Loom's animation without anyone watching: image rendering cannot show animation
- `make lab ARGS="--scenario Nested --frames <folder>"` - Play one scenario through once, writing the figure to images a dozen or so times a second (named by step and milliseconds), and quit. This is how to look at the middle of an animation: it captures the lab's own window as shown, which needs no screen-recording permission. A scenario with no steps is captured as it stands, for whatever flows along its lines. `--scenario <name>` also picks what `make lab` opens and what `--autoplay` plays
- In the running lab, Save Image saves the figure as it is that instant to the Desktop
- In the running lab, the inspector on the right says how the figure is drawn: its lines' routing, which starts as the scenario's own each time a scenario is picked. What is played (steps, appearing, the meter) stays below the figure
- In the running lab, scroll to move the figure, pinch or ⌘+ / ⌘− to zoom, and ⌘0 or Actual Size to go back to the usual size in the middle. At the usual size the figure is drawn as its numbers say; zooming magnifies it with `scaleEffect`, so words zoomed in on are soft
- `make lab ARGS="--snapshot <folder>"` - Draw every scenario (a gallery of figure kinds) into images in the folder and quit, to look through how figures read. Each image is cut to its figure, lines that reach past the nodes included, by `FigureRenderer`. Add a scenario as a file of its own in `Examples/LoomLab/Sources/LoomLab/Gallery/` (its figure, node IDs and styles together): a type conforming to `Scenario`, which is made with a step and a routing, and listed in `scenarios`. Each image draws a scenario's last step with its own routing

### Export
- `make export ARGS="--slide 4"` - Build the example deck's exporter app (`Examples/SwiftDexExampleExporter`) and record slide 4, numbered from 1 as the overview numbers them, to a `.mov` on the Desktop, then quit. One format at a time, and movies and gifs need `--slide`. `--slide 4,9` records several, one movie each, and a run such as `--slide 2-4` records slides 2 to 4 to one movie, through the transitions between them; `--format gif` writes gifs instead, made with gifski (`brew install gifski`), whose colours hold up on photos and video where ffmpeg's single palette dulls them; `--format pdf` draws every slide given (all, without `--slide`) to one PDF, as shapes and words rather than captured pixels, a page a slide with every click played, or a page a click with `--pdf-pages clicks`; `--output <folder>`, `--width`, `--fps`, `--lead`, `--interval` and `--tail` say where and how, and `--help` lists them
- `make export` without arguments opens the exporter's window instead: the format from a menu, the slides to export ticked in a list (every slide for a PDF, none for movies and gifs), the one selected played in a preview a click at a time, the format's settings beside it, and along the bottom the arguments that would export the same from a script. Movies and gifs are recorded in a second window, opened at the movie's size only while it records; a PDF is drawn from the preview. The CLI and the window share `ExportSettings`, and `ExportSettings.arguments` turns settings back into arguments
- A slide or a run is recorded from where its first slide starts, one click after another, until the last slide's last click has played out; the transition into the first slide is not. The exporter captures its own window, which needs no screen-recording permission, so the window must stay on screen while it records, and floats over other apps' windows until it is done: one that is covered stops its shaders and `TimelineView`s

### New decks and the Claude Code plugin
- `plugin/scripts/new-deck.sh <folder> --title "<title>"` - Make a deck of its own outside this repository: a Swift package with a `Slides` library, a `Talk` app and an `Export` app, run with `swift run`, with no Xcode project. `--simulators` adds SwiftDexSimulator, `--android` SwiftDexAndroid, and `--swift-dex .` uses this checkout in place of GitHub's main, to try a change to the library or the template. The template is in the script itself, so that it works through `curl | bash` too. An app run this way has no bundle, so `DeckScenes` and `DeckExporter` make it a regular app (`NSApplication.becomeRegularIfUnbundled`), or no key would reach it
- `plugin/` is a Claude Code plugin, and the repository its marketplace (`.claude-plugin/marketplace.json`). Only `plugin/` is copied when it is installed, so nothing in it may refer to a file outside it. Its skill, `new-deck`, says how to go about a talk, and leaves SwiftDex's API to the READMEs, which come with the package in the version the deck uses. Check it with `claude plugin validate ./plugin` and `claude plugin validate .`

### Development Dependencies
Development dependencies (swift-docc-plugin, swift-format, XcodeGen) are only included when `SWIFT_DEX_DEVELOPMENT` environment variable is set.

## Core Architecture

### Primary Components

**Deck**: Top-level container that defines a presentation flow
- Implements `Deck` protocol with a `title` (names its windows and exported files) and a `flow` property
- Can specify custom `DeckStyle` for presentation-wide styling
- Can draw a `background(at:)` behind every slide, one view for the whole talk: it stays put while slides change and while a camera moves, and is given a `DeckPosition` to draw from (its `progress`, 0 to 1). It is a sibling under the slides in `DeckView.presentation`, not a `background` of them, which would travel with their transitions. With one, slides are see-through, so a transition should fade the slide that leaves too; without one, slides are opaque in the style's `backgroundColor`, which also lies still behind them, or what is behind the deck would show as a thin line through the seam between two slides in a push. Thumbnails and PDF pages draw it with `isStaticRendering` set, when it should hold still
- Example: `MyDeck` in `Examples/SwiftDexExample/MyDeck.swift`

**Slide**: Individual presentation slides
- Implement `Slide` protocol with `content` and optional `background` views, and optional `notes` for the presenter  
- Can define `actionContainer` for animations using `@ActionContainerBuilder`
- Click-driven changes go through Actions; views inside a slide may still hold their own state (see State in Slides below)

**StandardLayoutSlide**: Scaffold for common slide layouts
- Provides `head`, `body`, and `auxiliary` view sections
- Uses `StandardScaffold` internally for consistent positioning
- Most example slides use this pattern

**Flow**: Defines slide sequences and transitions
- Chain slides using `.next()` method with optional `SlideTransition`
- Supports nested flows for organizing complex presentations
- Example transitions: `.push()`, `.matched()`, `.customPush()`

**DeckView / PresentationView / DeckScenes**: Drawing a deck, and presenting one
- `DeckView` (SwiftDex) draws a deck as its `DeckController` says and moves nothing by itself. It answers only input on what it draws: a click on a cell of the overview, the trackpad on a slide's camera. The controller holds only where in the deck it is (slide, click, `@SlideValue`s); whether the overview is open is the host's, given to `DeckView` as a binding, as a sheet is given `isPresented`
- SwiftDexPresenter makes only `DeckScenes` (and `DeckWindow`, its windows' identifiers) public: the views inside it share a `Talk`, which is its own, and mean nothing apart from it
- `PresentationView` (SwiftDexPresenter) is `DeckView` stepped through with clicks and keys. Keys are read with `onKeyPress` (`DeckKeys`), not `keyboardShortcut`. Either way an outer view hears a key before the focused view inside it does, so `DeckKeys` takes no key while a view that is typed in (an AppKit `NSTextInputClient`: a text field, a web page) holds the focus; a SwiftUI view that holds the focus, such as a moved camera, gets only the keys `DeckKeys` passes on. What a key means is `DeckCommand`, testable without a window
- `DeckScenes` (SwiftDexPresenter) is the app's scenes, windows with one part each: the preview window (`PreviewView`: slide list, the chosen slide, its notes), open at launch and closed while a talk plays; the presentation window (`PresentationView`, the slides alone), opened when Play in a Window is chosen (its title bar hidden until the pointer nears the top: `HoverTitleBar`, which polls the pointer because hover hardly reaches a view under the title bar), and the console window (`ConsoleView`, what only the presenter sees: notes, the next slide's thumbnail, the talk's clock, buttons to step and to stop, no slide), opened while the talk plays. All run on one `DeckController` in a `DeckSession`, which a talk starts afresh on (`randomAccess(slideNumber:)`, which rewinds even the slide it is on). While a talk plays, the session has a `Talk` too: what only a talk has, such as the overview and the clock (`startedAt`), made when the talk starts and gone when it ends, so the preview has no overview at all. The windows are given the `Talk` whole and change it only through `DeckCommand` (`perform(on:in:)`), from keys and buttons alike, so what may happen when, such as clicks and arrows leaving the slides alone while the overview covers them (`Talk.coversSlides`), is decided there. Escape ends the talk last of all, through `onExitCommand`, which unlike `onKeyPress` reaches the focused view first, so a moved camera answers it before the talk ends
- What a talk shows for a demo is a `Demo` (`Sources/SwiftDexPresenter/Demo/`), found by a `DemoSource`, which the app gives to `DeckScenes(deck:demos:)`; without any, only the fixed keys are in the key bindings window. There are three kinds: a simulator and an Android emulator, each in a module of its own, SwiftDexSimulator (`.simulators`) and SwiftDexAndroid (`.android`), which depend on the presenter, and a web page (`.web([WebDemo("Docs", url: …)])`, `WebDemo`), which is in the presenter, as WebKit is public API. The rest of the presenter knows only the two protocols. A `Demo` connects, lets go, draws itself in the space it is given, and has its buttons in a bar; the rest is the presenter's. `DemoStand`, held by the session across talks, has those bound to a number key, 1 to 9, each a `BoundDemo`, all connected at once: bound means connected. They are bound in the key bindings window (`KeyBindingsView`, a fourth window, opened from the preview's toolbar and closed when a talk starts), which also lists the fixed keys, and kept in the user defaults by source and ID. The stand looks at the sources every few seconds, connects to those bound that are there, and lets go of those that are gone, whose keys stay bound, to be connected to again when they are back. The `Talk` is made with it (`Talk.demos`) and has the one shown (`Talk.demo`, `Talk.isDemoPresented`), one at a time: a demo's key shows it, fading in place of another, or hides it, from either window, and the console has a button for each. Every key of a demo is held with ⌘ (⌘1 to ⌘9; the one that shows it hides it, and there is no other key to) and no other key of a talk is. They are `keyboardShortcut`s (`DeckKeys.demoShortcuts`), as a web page that has been clicked in takes every key, and `onKeyPress` never hears of one held with ⌘ then. `DeckKeys` takes the focus back when a demo goes, or no key would reach the talk. It is shown over the slides, blurred behind it (`OverSlides`), or beside them (`BesideSlides`), as `DemoStyle` says (chosen in the key bindings window, kept in the user defaults). `DemoStage` draws either, and puts the demo's buttons at the bottom right. A demo covers the slides as the overview does (`Talk.coversSlides`), so the arrows and clicks leave the talk alone, and G and Escape do nothing: Escape must not end the talk from under a demo. Beside each other, the slides and the demo have half of the window each for as long as it is shown: a demo is only given a space, and moves within it as it likes, without the slides moving or anything being timed around it. A source whose demos need something that is not on the Mac, such as `adb`, says so in `missing` (a `DemoRequirement`: a title, how to come by it, a command to copy), which only the key bindings window shows; `problem` is for there being no demo just now
- A device shown as a demo is drawn, touched, turned and folded in SwiftDexDevice (`Sources/SwiftDexDevice/`), a module every kind of device shares, internal to the package (`package` access, no product). It knows a device only as a `ConnectedDevice`: its shape, how it is held, a layer to show each screen in, and where a touch, a turn, a fold and Home are sent. `DeviceView` draws one and `DeviceControls` is its buttons (with Back among them for a device that `hasBack`, as Android's do); an iPhone or iPad and an Android device differ in their metal and buttons (`DeviceMake`). Neither the presenter nor where a screen comes from is known there
- A running simulator (`Sources/SwiftDexSimulator/`) is a `SimulatorDemo`, found by `SimulatorSource`. What is done with it while it is connected is `ConnectedSimulator`'s, a `ConnectedDevice` made when it is connected and gone when it is disconnected, as a `Talk` is: touching, turning and folding it (`DeviceFold`, a value), and its screens (`SimulatorDisplay`, one each: two for a Duo). A view shows one `ConnectedSimulator` for good, and is made again for another. The device is drawn as large as fits its space for the way up it is, folding does not change its size, and part way through a turn it is drawn narrower rather than over the slides (`DeviceGeometry.narrowed`). A screen is the IOSurface the simulator draws into, shown in a layer, in the device drawn around it, an iPhone, an iPad or an iPhone Duo, in Core Animation layers with depth: a body of slices, buttons standing out from its side (`DeviceLayers`, measured by `DeviceFrame`). A Duo is two plates turned in perspective about its hinge, the inner screen split across them and the outer screen on the back of the lower one, so it folds as a book closes; three buttons beside the turn button (`DeviceControls`) fold it closed, half open (how far on a slider shown over that button) and open, with a `vendordefined` event that moves its hinge (`SDXSimulatorPose`). How far it is open when it is connected is told by its hinge, in the motion stream below, not by which screen CoreDevice's `displayinfoupdates` says is lit: closed while it sleeps, that goes on naming the inner screen, which is black. A touch goes to the screen it is on by its display's ID. Clicks and drags on the screen reach the simulator as a finger (`DeviceLayerView`, which reads the mouse in AppKit so the click that brings its window forward counts too), a drag from its bottom edge goes home, and a dot shows the audience where it is touched. The surface stays upright however the device is turned, with the interface drawn turned in it, so the device and its screen are turned together the way the device is held, and animated as they turn: an app that turns with the device stands upright, and one that keeps upright lies on its side. That way up is `ConnectedSimulator.orientation`, asked of CoreDevice (`SDXSimulatorOrientationReader`), which does not tell of its changes, so it is read again after a turn and at every look at the running simulators; it is not a screen's `orientation`, which is its interface's, and says which edge goes home. A Duo says neither right: its way up is told by CoreDevice's `streamdevicemotionstate`, as it changes, and it takes a turn only as another `vendordefined` event, both through `SDXSimulatorPose`; on its inner screen every app turns with it. The device and its screen are both animated by SwiftUI, so that they move together frame by frame (an animation of Core Animation's own starts a frame sooner): the device is layers in a view that never moves, laid out again every frame from an `Animatable` view, and a click is found on the screen with `CALayer.convert`, which undoes the turn, so even part way through one; a button at the bottom right turns the device a quarter turn clockwise, as its symbol shows, with a GraphicsServices event to its `PurpleWorkspacePort`, and one beside it presses Home, through the digitizer's connection. Never register `SimScreen`'s own screen callbacks: they bring down the simulator's rendering service, which shuts the device down. Touches go to `dtuhidd` in the device (`SDXSimulatorDigitizer`), which may come up some seconds after the device boots, so it is tried again at every look at the running simulators. Xcode's private simulator frameworks are reached only from `SimulatorBridge`, an Objective-C target of its own. Its calls wait on CoreSimulator's service but may be made from any thread; only finding the devices and connecting, which can take a tenth of a second, are made on a queue of their own (`SimulatorQueue`)
- A running Android emulator (`Sources/SwiftDexAndroid/`) is an `AndroidDemo`, found by `AndroidSource` through `adb` (`ADB.find`: `ANDROID_HOME`, Android Studio's place, Homebrew's), and while it is connected a `ConnectedEmulator`, a `ConnectedDevice`. Its screen is video from scrcpy's server, which `ScrcpyConnection` sends to the emulator and runs there: H.264 decoded by `VideoDecoder` into surfaces a layer shows, with touches and Home sent back on a second connection (`ScrcpyMessages`). The server is in the module as scrcpy releases it (`Resources/scrcpy`, with its license; a test holds it to the release's checksum), since it must be of the very version it is spoken to in, and the protocol is scrcpy's own and may change with any: to update it, replace the file, `ScrcpyConnection.version` and the checksum, and read scrcpy's `doc/develop.md` against `ScrcpyMessages`. The video is asked for locked to the device's upright (`capture_orientation=@0`), so that the device and its screen turn together as a simulator's do. Which way up it is held is told by its accelerometer (`adb emu sensor get acceleration`), read after a turn and at every look; its corners and camera hole, which the video does not have, by `dumpsys display` (`EmulatorShape`), the corners drawn no rounder than leaves the clock whole. Only emulators are found, not real devices, and one that folds is drawn flat. `adb` blocks, so it is called on `AndroidQueue`

**Action**: Animations and dynamic behaviors within slides
- Applied sequentially when advancing through a slide
- Built-in actions: `Apply`, `ApplyByItem`, `Camera`, `Highlight`, `FlipByItem`
- Target elements using `ElementID` system (`.elementID()` modifier)

### Key Architectural Patterns

1. **Element Targeting**: Views can be tagged with `.elementID()` for action targeting
2. **Result Builders**: Uses `@ActionContainerBuilder` and `@ViewBuilder` extensively  
3. **Protocol-Based Design**: Core functionality defined through protocols (`Deck`, `Slide`, `Flow`, `Action`)
4. **State in Slides**: What changes on a click goes through Actions. Views inside a slide may still keep their own state with `@State` — interactive views are fine — but navigating back discards it, so a rewound slide renders as it did on first entry
5. **State shared across windows**: Plain `@State` forks between the presentation window and its mirrors (e.g. a presenter display). Use `@SlideValue` instead when both should show the same value: it is keyed by `ElementID`, lives in the controller's `SlideValueStore`, and is cleared on any backward step, jump, or slide transition. `VideoView` is the worked example.

### Custom Views
- **Bullets**: Bulleted list with item-by-item animations
- **Code**: Syntax-highlighted code blocks (uses Splash library)
- **Flipper**: Multi-step content views

## File Structure
- `Sources/SwiftDex/Core/` - Core protocols and implementations
- `Sources/SwiftDex/Action/` - Built-in action types  
- `Sources/SwiftDex/View/` - Custom presentation views
- `Sources/SwiftDex/Style/` - Styling system
- `Sources/SwiftDex/Preview/` - Preview helpers for development
- `Tests/SwiftDexTests/` - Test suite
- `Sources/Loom/` - Loom, the figure library (nodes and the lines between them). It knows nothing about SwiftDex
  - `Figure/` - The `Figure` protocol, `FigureView`, which draws one, and `FigureRenderer`, which draws one into an image just big enough to hold it
  - `Arrangement/` - `Row`, `Column`, `Empty`, `Cluster` (a box around some elements that lines cross) and the closed tree they build
  - `Node/` - `Connectable` (anything lines connect to), `Node` (content only; the frame is drawn from `NodeStyle`), `NodeID`, and `TextNode`, the stock node
  - `Line/` - `Line`, routing, `LineView`, which draws one, and `Waypoint`, which exists to steer lines
  - `Style/` - `NodeStyle`, `ClusterStyle`, `LineStyle`. Their numbers are points, drawn as they are: Loom has no scale of its own, and a figure shown larger is given styles with larger numbers
  - `Animation/` - How a figure's parts appear: `FigureAnimation` and the stand-ins behind it
- `Tests/LoomTests/` - Loom's test suite
- `Examples/SwiftDexExample/` - Example presentation demonstrating features. Its background is a Metal shader (`Common/Background/`), kept as a string and compiled as the app starts, since a `.metal` file needs Xcode's Metal toolchain, a separate download, to build
- `Examples/LoomLab/` - Loom's workbench (see Loom Lab above)
- `Sources/SwiftDexPresenter/` - Presenting: `DeckScenes` (the preview, presentation, console and key bindings windows), `PreviewView`, `PresentationView`, `ConsoleView`, the keys and clicks that step a talk, and `Demo/`, what a talk shows for a demo and how. It depends on SwiftDex; SwiftDex knows nothing about it
- `Sources/SwiftDexDevice/` - A device drawn around its live screen, touched, turned and folded, whatever kind it is: what the modules that show devices share. It depends on nothing, and is no product
- `Sources/SwiftDexSimulator/` - Running simulators as demos. It depends on SwiftDexPresenter, which knows nothing about it, and SwiftDexDevice, and is the only one to use SimulatorBridge: an app that does not import it has no private API in it
- `Sources/SwiftDexAndroid/` - Running Android emulators as demos, through `adb` and scrcpy's server, which it has a copy of. It depends on SwiftDexPresenter, which knows nothing about it, and SwiftDexDevice
- `Sources/SimulatorBridge/` - Objective-C: what SwiftDexSimulator needs of Xcode's private CoreSimulator and SimulatorKit, kept to itself
- `Sources/SwiftDexExport/` - Export: `DeckExporter`, a window that plays a deck's slides by themselves and writes them to movies, gifs and PDFs. It depends on SwiftDex; SwiftDex knows nothing about it
- `Examples/SwiftDexExampleExporter/` - The example deck again, as an app that exports it (see Export above)

## Platform Requirements
- macOS 26.0+
- Xcode 27+ (Swift 6.4, `swift-tools-version:6.4`). Nothing older is supported, so there is no fallback for older toolchains: Xcode 27's SDK builds toolbars with `ViewBuilder`, and its CoreSimulator takes a simulator's input only over DTUHID, not the legacy Indigo path
- No dependencies but the development ones (see Development Dependencies)