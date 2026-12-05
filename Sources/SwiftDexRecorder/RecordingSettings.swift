import Foundation

/// What to record and how: which slides, how long to dwell on each click, and
/// what the movies are like.
struct RecordingSettings: Sendable, Equatable {
    /// The slides to record, numbered from 1 as the overview numbers them.
    ///
    /// Empty when nothing was asked for.
    var slides: [Int] = []

    /// Whether every slide is to be recorded, whatever ``slides`` says.
    var allSlides = false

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

    /// Where the movies are written.
    var folder = URL.desktopDirectory

    /// Whether anything was asked to be recorded.
    var asksToRecord: Bool {
        allSlides || !slides.isEmpty
    }
}

extension RecordingSettings {
    /// What can be given, for when something given cannot be read.
    static let usage = """
        Records slides to movies and quits.

          --slide <n>[,<n>…] | all   The slides to record, numbered from 1
          --width <pixels>           How wide the movies are (default 1920)
          --fps <n>                  Frames a second, at most (default 30)
          --lead <seconds>           Held before the first click (default 1)
          --interval <seconds>       Given to each click (default 1.5)
          --tail <seconds>           Held after the last click (default 1.5)
          --output <folder>          Where the movies go (default the Desktop)

        Without --slide the recorder opens and records nothing.
        """

    /// Something given that cannot be read.
    struct ArgumentError: Error, CustomStringConvertible {
        var description: String
    }

    /// The settings `arguments` give, the rest left as they are by default.
    ///
    /// The first argument is taken to be the program, as in
    /// `CommandLine.arguments`. Arguments the recorder does not know are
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

            switch flag {
            case "--slide":
                let word = try value()
                if word == "all" {
                    allSlides = true
                    continue
                }
                for part in word.split(separator: ",") {
                    guard let number = Int(part), number > 0 else {
                        throw ArgumentError(description: "--slide takes slide numbers from 1, or all, not \(word)")
                    }
                    slides.append(number)
                }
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
