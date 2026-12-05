import SwiftDex
import SwiftUI

/// A window that plays a deck's slides by themselves and writes each to a
/// movie: for a README or a page to show what a slide does.
///
/// A deck is part of the app that presents it, so recording it takes an app
/// of its own built from the same deck:
///
/// ```swift
/// import SwiftDexRecorder
///
/// @main
/// struct Recorder: App {
///     var body: some Scene {
///         DeckRecorder(deck: MyDeck())
///     }
/// }
/// ```
///
/// Launched with arguments, it records what they say and quits, which makes it
/// something a script can run:
///
/// ```
/// Recorder --slide 3,5 --width 1280 --output Movies
/// ```
///
/// A slide is recorded from where it starts, one click after another until its
/// last is played out; the transition into it is not. The window shows the
/// slide as the movie will have it, and it is the window that is recorded, so
/// it has to stay on screen while it records. Run with `--help` for the
/// arguments there are.
public struct DeckRecorder<D: Deck>: Scene {
    let deck: D

    /// A recorder for `deck`, set by the arguments the app was launched with.
    public init(deck: D) {
        self.deck = deck
    }

    /// The recorder's one window.
    public var body: some Scene {
        Window(String("\(D.self) Recorder"), id: "recorder") {
            RecorderView(deck: deck, launch: Launch(arguments: CommandLine.arguments))
        }
        .windowResizability(.contentSize)
    }
}

/// What the app was launched to do.
enum Launch {
    /// To record, with these settings, and quit.
    case record(RecordingSettings)
    /// To open, with these settings to start from.
    case open(RecordingSettings)

    init(arguments: [String]) {
        if arguments.contains("--help") {
            print(RecordingSettings.usage)
            exit(0)
        }
        do {
            let settings = try RecordingSettings(arguments: arguments)
            self = settings.asksToRecord ? .record(settings) : .open(settings)
        }
        catch {
            print("\(error)\n\n\(RecordingSettings.usage)")
            exit(1)
        }
    }

    var settings: RecordingSettings {
        switch self {
        case .record(let settings), .open(let settings):
            settings
        }
    }
}
