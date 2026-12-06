import Foundation

/// What to export and how: which slides, to what, how long to dwell on each
/// click, and what the files are like.
struct ExportSettings: Sendable, Equatable {
    /// The runs of slides to export, numbered from 1 as the overview numbers
    /// them; every slide, each on its own, when empty.
    ///
    /// Each run is recorded to a movie or a gif of its own: a run of one
    /// slide is a slide on its own, a longer run plays from the first slide
    /// to the last, through the transitions between them. A PDF holds every
    /// slide of every run.
    var runs: [ClosedRange<Int>] = []

    /// How wide the movies are, in pixels.
    ///
    /// How tall follows from the deck's slide size.
    var width = 1920

    /// How many frames a second to capture, at most.
    var fps = 30

    /// How long a slide is held before its first click.
    var lead: Duration = .seconds(1)

    /// How long each click is given before the next.
    var interval: Duration = .seconds(1.5)

    /// How long the last click is given before the movie ends.
    var tail: Duration = .seconds(1.5)

    /// What the slides are written to.
    var formats: [Format] = [.mov]

    /// What each page of a PDF shows.
    var pdfPages: PDFPages = .last

    /// Where the movies are written.
    var folder = URL.desktopDirectory

    /// Whether anything was asked to be exported: whether slides or formats
    /// were given.
    var asksToExport = false
}

extension ExportSettings {
    /// What a slide can be written to.
    enum Format: String, CaseIterable, Sendable {
        /// A movie, written in the app.
        case mov
        /// A gif, made from frames by gifski, installed outside the app.
        case gif
        /// A PDF of every slide asked for, drawn as shapes and words rather
        /// than captured.
        case pdf
    }

    /// What each page of a PDF shows.
    enum PDFPages: String, CaseIterable, Sendable {
        /// A slide with every click played: a page a slide.
        case last
        /// A slide before its first click and after each: a page a click.
        case clicks
    }
}

extension ExportSettings {
    /// What can be given, for when something given cannot be read.
    static let usage = """
        Exports slides to movies, gifs or a PDF and quits.

          --slide <n>,<n>-<n>…       The slides to export, numbered from 1
                                     (default all). To movies and gifs, each
                                     slide to a file of its own, and a run
                                     such as 2-4 to one, transitions and all;
                                     to a PDF, all of them
          --format mov,gif,pdf       What they are written to (default mov)
          --pdf-pages last|clicks    A PDF page a slide, every click played,
                                     or a page a click (default last)
          --width <pixels>           How wide, in pixels (default 1920)
          --fps <n>                  Frames a second, at most (default 30)
          --lead <seconds>           Held before the first click (default 1)
          --interval <seconds>       Given to each click (default 1.5)
          --tail <seconds>           Held after the last click (default 1.5)
          --output <folder>          Where they go (default the Desktop)

        Gifs are made with gifski (brew install gifski).
        Without --slide or --format the exporter opens and exports nothing.
        """

    /// Something given that cannot be read.
    struct ArgumentError: Error, CustomStringConvertible {
        var description: String
    }

    /// The settings `arguments` give, the rest left as they are by default.
    ///
    /// The first argument is taken to be the program, as in
    /// `CommandLine.arguments`. Arguments the exporter does not know are
    /// passed over, for those an app or Xcode adds of its own.
    init(arguments: [String]) throws {
        var rest = arguments.dropFirst()
        while let flag = rest.popFirst() {
            /// The word after the flag.
            func value() throws -> String {
                guard let next = rest.popFirst() else {
                    throw ArgumentError(description: "\(flag) needs a value")
                }
                return next
            }
            /// The word after the flag, as a number above zero.
            func positive<T: LosslessStringConvertible & Comparable & Numeric>(_: T.Type) throws -> T {
                let word = try value()
                guard let number = T(word), number > 0 else {
                    throw ArgumentError(description: "\(flag) takes a number above zero, not \(word)")
                }
                return number
            }
            /// The word after the flag, as seconds that may be zero.
            func seconds() throws -> Duration {
                let word = try value()
                guard let number = Double(word), number >= 0 else {
                    throw ArgumentError(description: "\(flag) takes seconds, not \(word)")
                }
                return .seconds(number)
            }

            /// The word after the flag, as a list of names separated by
            /// commas, each once.
            func list<T: RawRepresentable<String> & CaseIterable & Equatable>(_: T.Type) throws -> [T] {
                let word = try value()
                var items: [T] = []
                for part in word.split(separator: ",") {
                    guard let item = T(rawValue: String(part)) else {
                        let names = T.allCases.map(\.rawValue).joined(separator: ", ")
                        throw ArgumentError(description: "\(flag) takes \(names), not \(part)")
                    }
                    if !items.contains(item) {
                        items.append(item)
                    }
                }
                guard !items.isEmpty else {
                    throw ArgumentError(description: "\(flag) needs a value")
                }
                return items
            }

            switch flag {
            case "--slide":
                asksToExport = true
                let word = try value()
                for part in word.split(separator: ",") {
                    let ends = part.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
                    guard
                        (1...2).contains(ends.count),
                        let first = ends.first ?? nil,
                        let last = ends.last ?? nil,
                        0 < first, first <= last
                    else {
                        throw ArgumentError(
                            description: "--slide takes slide numbers from 1 or runs such as 2-4, not \(part)"
                        )
                    }
                    runs.append(first...last)
                }
            case "--format":
                asksToExport = true
                formats = try list(Format.self)
            case "--pdf-pages":
                let word = try value()
                guard let pages = PDFPages(rawValue: word) else {
                    throw ArgumentError(description: "--pdf-pages takes last or clicks, not \(word)")
                }
                pdfPages = pages
            case "--width":
                width = try positive(Int.self)
            case "--fps":
                fps = try positive(Int.self)
            case "--lead":
                lead = try seconds()
            case "--interval":
                interval = try seconds()
            case "--tail":
                tail = try seconds()
            case "--output":
                folder = URL(filePath: try value(), directoryHint: .isDirectory)
            default:
                continue
            }
        }
    }
}
