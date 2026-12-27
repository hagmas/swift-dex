---
name: example
description: Opens SwiftDex's example deck, to see what slides written in SwiftUI can do. Use when the user asks to see, try or run SwiftDex's example, sample or demo deck.
allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/skills/example/scripts/example.sh" *), Bash("${CLAUDE_PLUGIN_ROOT}/skills/example/scripts/example.sh")
---

# Open the example deck

It needs macOS 26 and Xcode 27, both or later. If `xcodebuild -version` says there is no such Xcode, say so and stop.

Run `scripts/example.sh`, which is beside this file, by its full path and in the background, as it runs until the user quits the deck:

```bash
"<this skill's folder>/scripts/example.sh"
```

It gets the deck from GitHub into the caches folder, builds it and opens its window. The first time takes about half a minute; later it only fetches what is new. It writes outside the current folder and opens a window, so if your commands run in a sandbox, ask the user to let it run outside, from the start: in it, it fails.

Watch what it prints until the window is open or it fails, and if it fails, say why. Then tell the user how to look through it: the play button starts the talk, a click or `→` goes on, `Esc` ends it. Say where the slides are, which it prints, for whoever wants to see how one is written.

To change a slide or keep one, copy it into a deck of their own, which the `new-deck` skill makes: the copy in the caches is replaced when there is a newer one.
