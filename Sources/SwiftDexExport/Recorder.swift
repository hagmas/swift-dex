import AppKit
import SwiftDex

/// Plays slides one click after another in a window and records the window
/// as they play, or draws them to a PDF.
@MainActor
struct Recorder<D: Deck> {
    let controller: DeckController<D>
    /// A view just where the slide is, in the window that shows it: needed
    /// to record movies and gifs, and not to draw a PDF.
    let slide: NSView?
    let settings: ExportSettings
    /// Told what is being done, what was written, and what went wrong.
    let report: @MainActor (ExportReport) -> Void

    /// The size of a movie `width` pixels wide, as tall as the deck's slides
    /// are for that width.
    ///
    /// Both are even, as the encoder wants them.
    static func movieSize(width: Int) -> (width: Int, height: Int) {
        let slide = D.deckStyle.slideSize
        let width = max(2, width / 2 * 2)
        let height = max(2, Int((CGFloat(width) * slide.height / slide.width / 2).rounded()) * 2)
        return (width, height)
    }

    /// The size to draw a slide at so that it covers all of `size`: as large
    /// or larger, in the shape the deck's slides have.
    ///
    /// ``movieSize(width:)`` rounds the height, so the movie's shape can be a
    /// little off the slide's. A slide fitted inside it would leave a thin
    /// line of the window along two edges.
    static func slideSize(covering size: CGSize) -> CGSize {
        let slide = D.deckStyle.slideSize
        let scale = max(size.width / slide.width, size.height / slide.height)
        return CGSize(width: slide.width * scale, height: slide.height * scale)
    }

    /// Records every slide asked for, reporting what was written; whether all
    /// of them were.
    func run() async -> Bool {
        let records = settings.format != .pdf
        if records && !WindowCapture.isAvailable {
            report(.failed("This macOS offers no way to capture a window, so nothing can be recorded"))
            return false
        }
        // Before anything is recorded, rather than after each slide.
        if settings.format == .gif && Gifski.executable == nil {
            report(.failed("Gifs are made with gifski, which is not installed: \(Gifski.installation)"))
            return false
        }
        let runs = settings.runs.isEmpty ? (1...controller.slideCount).map { $0...$0 } : settings.runs
        if let missing = runs.map(\.upperBound).first(where: { $0 > controller.slideCount }) {
            report(.failed("There is no slide \(missing): the deck has \(controller.slideCount)"))
            return false
        }
        do {
            try FileManager.default.createDirectory(at: settings.folder, withIntermediateDirectories: true)
        }
        catch {
            report(.failed("Could not make \(settings.folder.path): \(error.localizedDescription)"))
            return false
        }

        // Kept from napping while it is not the app in front, which would
        // slow its animation to a crawl.
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .latencyCritical],
            reason: "Recording slides"
        )
        defer { ProcessInfo.processInfo.endActivity(activity) }

        // Long enough for the window to be up and drawn.
        try? await Task.sleep(for: .seconds(1))

        if records {
            for (number, run) in runs.enumerated() {
                let counted = runs.count > 1 ? " (\(number + 1) of \(runs.count))" : ""
                report(.doing("Recording \(Self.name(of: run))\(counted)"))
                do {
                    let output = try await record(run)
                    report(.wrote(output.url, details: output.details))
                }
                catch is CancellationError {
                    report(.failed("Stopped recording \(Self.name(of: run))"))
                    return false
                }
                catch {
                    report(.failed("Could not record \(Self.name(of: run)): \(error)"))
                    return false
                }
            }
        }
        else {
            // Every slide of every run, each once, in the order given.
            var slides: [Int] = []
            for slide in runs.joined() where !slides.contains(slide) {
                slides.append(slide)
            }
            let name = settings.runs.isEmpty ? fileTitle : "\(fileTitle) \(Self.name(of: settings.runs))"
            let url = settings.folder.appending(path: "\(name).pdf")
            do {
                let pages = try await writePDF(of: slides, to: url)
                report(.wrote(url, details: "\(pages) pages\(Output.size(of: url).map { ", \($0)" } ?? "")"))
            }
            catch is CancellationError {
                report(.failed("Stopped drawing \(url.lastPathComponent)"))
                return false
            }
            catch {
                report(.failed("Could not write \(url.path): \(error)"))
                return false
            }
        }
        return true
    }

    /// The deck's title as the start of a file's name: a slash or a colon,
    /// which a name cannot hold, becomes a dash.
    private var fileTitle: String {
        String(controller.title.map { $0 == "/" || $0 == ":" ? "-" : $0 })
    }

    /// What a run of slides is called, in what is said and in its files'
    /// names.
    static func name(of run: ClosedRange<Int>) -> String {
        name(of: [run])
    }

    /// What some runs of slides are called together: `slide 4`, `slides 2-4`
    /// or `slides 2-4,7`.
    static func name(of runs: [ClosedRange<Int>]) -> String {
        let isOne = runs.count == 1 && runs[0].count == 1
        return "\(isOne ? "slide" : "slides") \(ExportSettings.slides(runs))"
    }

    /// Records the slides in `run`, numbered from 1, from where the first
    /// starts to the last click of the last played out, to the format asked
    /// for.
    ///
    /// Each slide is played through to its last click, then left for the next
    /// with the transition between them.
    private func record(_ run: ClosedRange<Int>) async throws -> Output {
        go(to: run.lowerBound - 1)
        // Long enough for the slide to be drawn before it is recorded.
        try await Task.sleep(for: .seconds(0.5))

        guard let slide, let window = slide.window else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "The window is gone"])
        }
        let size = Self.movieSize(width: settings.width)
        let name = "\(fileTitle) \(Self.name(of: run))"
        let movie =
            settings.format == .mov
            ? try MovieWriter(
                url: settings.folder.appending(path: "\(name).mov"),
                width: size.width,
                height: size.height,
                fps: settings.fps
            ) : nil
        let frames = settings.format == .gif ? try FrameFolder() : nil
        defer { frames?.remove() }

        let capture = Self.capture(
            window: window,
            slide: slide.convert(slide.bounds, to: nil),
            into: ([movie, frames] as [(any FrameSink)?]).compactMap { $0 },
            every: .seconds(1) / settings.fps
        )

        // Played out once the run's last slide is at its last click.
        let last = run.upperBound - 1
        var isPlayedOut: Bool {
            controller.slideNumber == last && controller.currentClick == controller.totalClicks
        }
        do {
            try await Task.sleep(for: settings.lead)
            if isPlayedOut {
                try await Task.sleep(for: settings.tail)
            }
            while !isPlayedOut {
                // A click, or the transition to the next slide once there are
                // none left.
                controller.forward()
                try await Task.sleep(for: isPlayedOut ? settings.tail : settings.interval)
            }
        }
        catch {
            // Stopped: capturing, off the main actor, is not stopped with it.
            capture.cancel()
            _ = try? await capture.value
            throw error
        }

        capture.cancel()
        let taken = try await capture.value

        if let frames {
            let sequence = frames.frames(atFPS: settings.fps)
            let url = settings.folder.appending(path: "\(name).gif")
            report(.doing("Making \(url.lastPathComponent)"))
            let clock = ContinuousClock()
            let start = clock.now
            try await Gifski.makeGif(from: sequence, width: size.width, fps: settings.fps, to: url)
            return Output(url: url, frames: sequence.count, taken: taken, making: clock.now - start)
        }
        guard let movie else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "Nothing was written"])
        }
        return Output(url: movie.url, frames: movie.frames, taken: taken)
    }

    /// Goes to the start of the slide at `index`, even the one it is on.
    func go(to index: Int) {
        controller.randomAccess(slideNumber: index)
    }

    /// Captures the part of `window` that `slide` covers, handing each frame
    /// to `sinks` until cancelled.
    ///
    /// `slide` is in the coordinates of the window, measured from its
    /// bottom-left corner as AppKit measures.
    ///
    /// It is captured every `interval`, or as often as it can be if that is
    /// less often.
    ///
    /// The window is captured off the main actor, leaving it free to go on
    /// animating: capturing it there would hold each frame up.
    private static func capture(
        window: NSWindow,
        slide: CGRect,
        into sinks: [any FrameSink],
        every interval: Duration
    ) -> Task<Capture, any Error> {
        let number = window.windowNumber
        let width = window.frame.width
        // Measured from the top of the window instead of the bottom.
        let slide = CGRect(
            x: slide.minX,
            y: window.frame.height - slide.maxY,
            width: slide.width,
            height: slide.height
        )

        return Task.detached {
            let clock = ContinuousClock()
            let start = clock.now
            var next = start
            var captured = 0
            var missed = 0
            while !Task.isCancelled {
                if let image = WindowCapture.image(ofWindow: number, width: width, in: slide) {
                    let time = clock.now - start
                    for sink in sinks {
                        sink.append(image, at: time)
                    }
                    captured += 1
                }
                else {
                    missed += 1
                }
                // On to the next tick, passing over any already gone by.
                next += interval
                let now = clock.now
                if next < now {
                    next = now
                }
                do {
                    try await Task.sleep(until: next, clock: clock)
                }
                catch {
                    break
                }
            }
            let duration = clock.now - start
            for sink in sinks {
                try await sink.finish(at: duration)
            }
            if captured == 0 {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "No frame could be captured"])
            }
            return Capture(frames: captured, duration: duration, missed: missed)
        }
    }
}

/// How capturing a slide went.
struct Capture: Sendable {
    /// Frames captured.
    let frames: Int
    let duration: Duration
    /// Captures the window gave nothing for.
    let missed: Int
}

/// What a recorder has to say as it goes.
enum ExportReport: Sendable {
    /// What it is doing now.
    case doing(String)
    /// A file it wrote, and what it is like.
    case wrote(URL, details: String)
    /// What stopped it.
    case failed(String)

    /// The report as a line for the terminal, for what is worth saying
    /// there: nothing while the work goes on.
    var line: String? {
        switch self {
        case .doing:
            nil
        case .wrote(let url, let details):
            "\(url.path) — \(details)"
        case .failed(let message):
            message
        }
    }
}

/// A file written, and how it went.
struct Output {
    let url: URL
    /// Frames written to it.
    let frames: Int
    let taken: Capture
    /// How long it took to make, for a file made after capturing.
    var making: Duration?

    /// How big the file at `url` is, as people write it.
    static func size(of url: URL) -> String? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map {
            ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file)
        }
    }

    /// What the file is like and how it was taken.
    var details: String {
        let seconds = taken.duration / .seconds(1)
        let rate = Double(taken.frames) / seconds
        let size = Self.size(of: url)
        var line = "\(frames) frames, \(String(format: "%.1f", seconds)) s"
        line += ", captured at \(String(format: "%.1f", rate)) fps"
        if let size {
            line += ", \(size)"
        }
        if let making {
            line += ", made in \(String(format: "%.1f", making / .seconds(1))) s"
        }
        if taken.missed > 0 {
            line += ", \(taken.missed) captures failed"
        }
        return line
    }
}
