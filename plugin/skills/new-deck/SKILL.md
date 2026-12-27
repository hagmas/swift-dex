---
name: new-deck
description: Makes a presentation with SwiftDex, slides written in SwiftUI and presented on a Mac. Use when the user asks for a new talk, presentation, deck or slides made with SwiftDex or SwiftUI, or to be presented live from their Mac with animations, code, figures or a running iOS simulator.
argument-hint: "[what the talk is about]"
allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/skills/new-deck/scripts/new-deck.sh" *)
---

# Make a deck with SwiftDex

It needs macOS 26 and Xcode 27, both or later. If `xcodebuild -version` says there is no such Xcode, say so and stop.

The `swift` commands below write to caches outside the folder, fetch packages and open windows. If your commands run in a sandbox, ask the user to let these run outside it, from the start: in it they fail.

## 1. Settle what the talk is

From what was asked: the subject, who it is for, how long, and the language to write in, which is the user's own unless they say otherwise. Choose what is not said and tell the user what you chose. Ask only when there is nothing to write from.

If the talk is about code or documents at hand, read them first. Do not make up facts, numbers or quotes: leave out what you cannot support, or mark it for the user to fill in.

## 2. Make the package

Run `scripts/new-deck.sh`, which is beside this file, by its full path:

```bash
"<this skill's folder>/scripts/new-deck.sh" <folder> --title "<title>"
```

Make it where the user says, or else in a new folder of its own named after the talk, in the current folder. If the current folder is inside a git repository that the talk is not part of, make it beside the repository instead. Add `--simulators` if the talk will show an app in an iOS simulator, and `--android` if in an Android emulator.

Then, in the new folder, run `swift build`. The first time takes about half a minute, and it fetches SwiftDex's documentation too.

## 3. Read before writing

Read the new folder's `AGENTS.md`. It says where everything is, SwiftDex's documentation included. Read SwiftDex's README there in full: its API is not one to guess at. Read Loom's too if a slide has a figure, and look at the example deck for how a whole one is put together.

## 4. Write the slides

- Replace the two slides that come with the package, `TitleSlide.swift` and `Agenda.swift`. Give each slide a file.
- One idea a slide, in few words. What is said aloud goes in `notes`, and all of it together fits the time there is: about 130 words a minute in English, 300 characters in Japanese.
- Show rather than list: a figure, a piece of code, a big number, a picture. Not every slide is bullets. When the subject is something seen or in motion, put the thing itself on the slide, running, not only its code or a symbol for it. If code stands beside it, the two say the same.
- Tell it with clicks: what is said in steps comes in steps, such as points one at a time, a figure that grows, or a line of code picked out as it is explained. A talk where no slide has a click is a document. Do it with actions, not a button to press on the slide, so that the presenter's click or key drives it. Leave out motion that says nothing.
- Give the deck a look of its own in `MyDeckStyle.swift`, to suit the subject, and keep to it.
- Line things up: a slide's body starts at the same left edge as its title, and boxes in a row are the same height. Keep words at 32 points or more on a slide 1920 wide.

## 5. Look at it, and fix it

```bash
swift run Export --format pdf --pdf-pages clicks --output out
swift Scripts/pages.swift "out/<title>.pdf"
```

This draws a page for every click of every slide, and says where the PDF is, then an image of each page in a folder beside it. Open every image and look at it, not just the PDF's text. Fix what is off, then draw and look again: words cut off or running over each other, text too small to read from the back of a room, a slide too full or oddly empty, one that is empty before its first click, things that jump between clicks or do not line up. Do this until every page is right, and always once more after the last change.

The pages show where things come to rest, not how they move. If a slide moves in a way of its own, more than things fading in and slides changing, look at that too:

```bash
swift run Export --format mov --slide 3 --output out
swift Scripts/frames.swift "out/<title> slide 3.mov"
```

This records a window on the user's screen, for a few seconds a slide, and the mouse and the keyboard must be left alone meanwhile. Ask before starting it. The second command lays the frames out in images, a tenth of a second apart: check that each part moves when and how it should.

## 6. Hand it over

Open it with `swift run Talk`, in the background, as it runs until the user quits it. Tell the user where the folder is, what each slide is in a line, anything they need to fill in, and how to present: the play button starts the talk, a click or `→` goes on, `Esc` ends it.
