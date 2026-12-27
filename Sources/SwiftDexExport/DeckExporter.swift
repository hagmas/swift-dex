import SwiftDex
import SwiftUI

/// A window that plays a deck's slides by themselves and writes them to movies
/// or gifs, for a README or a page to show what a slide does, or draws them to
/// a PDF to hand out.
///
/// A deck is part of the app that presents it, so exporting it takes an app
/// of its own built from the same deck:
///
/// ```swift
/// import SwiftDexExport
///
/// @main
/// struct Exporter: App {
///     var body: some Scene {
///         DeckExporter(deck: MyDeck())
///     }
/// }
/// ```
///
/// Launched without arguments, it opens a window to choose the slides from,
/// look through them click by click, and export them; the window shows the
/// arguments that would export the same. Launched with arguments, it exports
/// what they say and quits, which makes it something a script can run:
///
/// ```
/// Exporter --slide 3,5-7 --format gif --width 960 --output Movies
/// Exporter --format pdf
/// ```
///
/// One format is exported at a time. Movies and gifs need `--slide`; a PDF
/// without it holds every slide.
///
/// To movies and gifs, each slide given is recorded to a file of its own, and each run such as
/// `5-7` to one file. A slide is recorded from where it starts, one click
/// after another until its last is played out; the transition into it is not.
/// A run goes on from each slide to the next, transition and all, until the
/// last slide's last click is played out. A window shows the slide as the
/// movie will have it, and it is the window that is recorded, so it has to
/// stay on screen while it records. Gifs are made with gifski,
/// installed outside the app.
///
/// A PDF holds every slide given, drawn rather than recorded, so its shapes
/// and words stay sharp and can be selected: a page a slide with every click
/// played, or with `--pdf-pages clicks` a page a click. Run with `--help` for
/// the arguments there are.
public struct DeckExporter<D: Deck>: Scene {
    private let launch: Launch
    @State private var model: ExportModel<D>

    /// An exporter for `deck`, set by the arguments the app was launched with.
    public init(deck: D) {
        let launch = Launch(arguments: CommandLine.arguments)
        self.launch = launch
        if case .open = launch {
            NSApplication.becomeRegularIfUnbundled()
        }
        _model = State(initialValue: ExportModel(deck: deck, settings: launch.settings))
    }

    /// The exporter's window, and the window movies and gifs are recorded in.
    public var body: some Scene {
        Window("\(model.deck.title) Export", id: "exporter") {
            switch launch {
            case .export(let settings):
                CaptureView(deck: model.deck, settings: settings) { report in
                    if let line = report.line {
                        print(line)
                    }
                } done: { succeeded in
                    exit(succeeded ? 0 : 1)
                }
            case .open:
                ExportPanel(model: model)
            }
        }
        .windowResizability(.contentSize)

        Window(String("Recording"), id: Self.recordingID) {
            RecordingWindow(model: model)
        }
        .windowResizability(.contentSize)
    }

    static var recordingID: String {
        "recording"
    }
}

/// What the app was launched to do.
enum Launch {
    /// To export, with these settings, and quit.
    case export(ExportSettings)
    /// To open, with these settings to start from.
    case open(ExportSettings)

    init(arguments: [String]) {
        if arguments.contains("--help") {
            print(ExportSettings.usage)
            exit(0)
        }
        do {
            let settings = try ExportSettings(arguments: arguments)
            self = settings.asksToExport ? .export(settings) : .open(settings)
        }
        catch {
            print("\(error)\n\n\(ExportSettings.usage)")
            exit(1)
        }
    }

    var settings: ExportSettings {
        switch self {
        case .export(let settings), .open(let settings):
            settings
        }
    }
}
