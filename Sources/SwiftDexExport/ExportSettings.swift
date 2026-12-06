import Foundation

/// What to export and how: which slides, to what, how long to dwell on each
/// click, and what the files are like.
struct ExportSettings: Sendable, Equatable {
    /// The runs of slides to export, numbered from 1 as the overview numbers
    /// them.
    ///
    /// Each run is recorded to a movie or a gif of its own: a run of one
    /// slide is a slide on its own, a longer run plays from the first slide
    /// to the last, through the transitions between them. Movies and gifs
    /// need them given. A PDF holds every slide of every run, and every slide
    /// of the deck when there are none.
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

    /// What the slides are written to: one format at a time, as each has
    /// settings of its own.
    var format: Format = .mov

    /// What each page of a PDF shows.
    var pdfPages: PDFPages = .last

    /// Where the movies are written.
    var folder = URL.desktopDirectory

    /// Whether anything was asked to be exported: whether slides or a format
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

          --format mov|gif|pdf       What they are written to (default mov)
          --slide <n>,<n>-<n>…       The slides to export, numbered from 1.
                                     To movies and gifs, each slide to a file
                                     of its own, and a run such as 2-4 to
                                     one, transitions and all: needed for
                                     them. To a PDF, all of them in one
                                     (default every slide)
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

            /// The word after the flag, as one of the names `T` has.
            func choice<T: RawRepresentable<String> & CaseIterable>(_: T.Type) throws -> T {
                let word = try value()
                guard let item = T(rawValue: word) else {
                    let names = T.allCases.map(\.rawValue).joined(separator: ", ")
                    throw ArgumentError(description: "\(flag) takes one of \(names), not \(word)")
                }
                return item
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
                format = try choice(Format.self)
            case "--pdf-pages":
                pdfPages = try choice(PDFPages.self)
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
        // Every slide of a deck, each to a movie of its own, is seldom what
        // is wanted and takes a while: movies and gifs are of slides chosen.
        if asksToExport && format != .pdf && runs.isEmpty {
            throw ArgumentError(description: "--format \(format.rawValue) needs --slide: the slides to record")
        }
    }
}

extension ExportSettings {
    /// The arguments that ask for these settings, for an export to be run
    /// again from a script: the format, the slides, and whatever is not as
    /// it is by default and matters to the format.
    var arguments: [String] {
        let defaults = ExportSettings()
        var arguments = ["--format", format.rawValue]
        if !runs.isEmpty {
            arguments += ["--slide", Self.slides(runs)]
        }
        switch format {
        case .pdf:
            if pdfPages != defaults.pdfPages {
                arguments += ["--pdf-pages", pdfPages.rawValue]
            }
        case .mov, .gif:
            if width != defaults.width {
                arguments += ["--width", "\(width)"]
            }
            if fps != defaults.fps {
                arguments += ["--fps", "\(fps)"]
            }
            for (flag, value, byDefault) in [
                ("--lead", lead, defaults.lead),
                ("--interval", interval, defaults.interval),
                ("--tail", tail, defaults.tail),
            ] where value != byDefault {
                arguments += [flag, Self.seconds(value)]
            }
        }
        if folder.standardizedFileURL != defaults.folder.standardizedFileURL {
            arguments += ["--output", folder.path(percentEncoded: false)]
        }
        return arguments
    }

    /// ``arguments`` as they are typed in a shell, each quoted that needs to
    /// be.
    var commandLine: String {
        arguments.map { argument in
            let plain = argument.allSatisfy { $0.isLetter || $0.isNumber || "-_.,/:+=@%".contains($0) }
            return plain ? argument : "'" + argument.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
        }
        .joined(separator: " ")
    }

    /// Slides as `--slide` takes them: `2-4,7`.
    static func slides(_ runs: [ClosedRange<Int>]) -> String {
        runs.map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)-\($0.upperBound)" }
            .joined(separator: ",")
    }

    /// Seconds as they are written: `1.5`, `2`.
    private static func seconds(_ duration: Duration) -> String {
        let seconds = duration / .seconds(1)
        return seconds == seconds.rounded() ? "\(Int(seconds))" : "\(seconds)"
    }

    /// `slides` as runs in order: each slide a run of its own, or with
    /// `joined`, slides in a row as one run.
    static func runs(of slides: some Collection<Int>, joined: Bool) -> [ClosedRange<Int>] {
        var runs: [ClosedRange<Int>] = []
        for slide in Set(slides).sorted() {
            if joined, let last = runs.last, last.upperBound + 1 == slide {
                runs[runs.count - 1] = last.lowerBound...slide
            }
            else {
                runs.append(slide...slide)
            }
        }
        return runs
    }
}
