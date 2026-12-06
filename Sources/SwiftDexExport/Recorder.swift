import AppKit
import SwiftDex

/// Plays slides one click after another in a window and records the window
/// as they play, or draws them to a PDF.
@MainActor
struct Recorder<D: Deck> {
    let controller: DeckController<D>
    /// A view just where the slide is, in the window that shows it.
    let slide: NSView
    let settings: ExportSettings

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

    /// Records every slide asked for, saying what was written; whether all of
    /// them were.
    func run() async -> Bool {
        let records = settings.formats.contains(.mov) || settings.formats.contains(.gif)
        if records && !WindowCapture.isAvailable {
            print("This macOS offers no way to capture a window, so nothing can be recorded")
            return false
        }
        // Before anything is recorded, rather than after each slide.
        if settings.formats.contains(.gif) && Gifski.executable == nil {
            print("Gifs are made with gifski, which is not installed: \(Gifski.installation)")
            return false
        }
        let runs = settings.runs.isEmpty ? (1...controller.slideCount).map { $0...$0 } : settings.runs
        if let missing = runs.map(\.upperBound).first(where: { $0 > controller.slideCount }) {
            print("There is no slide \(missing): the deck has \(controller.slideCount)")
            return false
        }
        do {
            try FileManager.default.createDirectory(at: settings.folder, withIntermediateDirectories: true)
        }
        catch {
            print(error)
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
            for run in runs {
                do {
                    for output in try await record(run) {
                        print(output)
                    }
                }
                catch {
                    print("Could not record \(Self.name(of: run)): \(error)")
                    return false
                }
            }
        }
        if settings.formats.contains(.pdf) {
            // Every slide of every run, each once, in the order given.
            var slides: [Int] = []
            for slide in runs.joined() where !slides.contains(slide) {
                slides.append(slide)
            }
            let name = settings.runs.isEmpty ? "\(D.self)" : "\(D.self) \(Self.name(of: settings.runs))"
            let url = settings.folder.appending(path: "\(name).pdf")
            do {
                let pages = try await writePDF(of: slides, to: url)
                print("\(url.path) — \(pages) pages\(Output.size(of: url).map { ", \($0)" } ?? "")")
            }
            catch {
                print("Could not write \(url.path): \(error)")
                return false
            }
        }
        return true
    }

    /// What a run of slides is called, in what is said and in its files'
    /// names.
    static func name(of run: ClosedRange<Int>) -> String {
        name(of: [run])
    }

    /// What some runs of slides are called together: `slide 4`, `slides 2-4`
    /// or `slides 2-4,7`.
    static func name(of runs: [ClosedRange<Int>]) -> String {
        let numbers = runs.map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)-\($0.upperBound)" }
        let isOne = runs.count == 1 && runs[0].count == 1
        return "\(isOne ? "slide" : "slides") \(numbers.joined(separator: ","))"
    }

    /// Records the slides in `run`, numbered from 1, from where the first
    /// starts to the last click of the last played out, to every format asked
    /// for.
    ///
    /// Each slide is played through to its last click, then left for the next
    /// with the transition between them.
    private func record(_ run: ClosedRange<Int>) async throws -> [Output] {
        go(to: run.lowerBound - 1)
        // Long enough for the slide to be drawn before it is recorded.
        try await Task.sleep(for: .seconds(0.5))

        guard let window = self.slide.window else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "The window is gone"])
        }
        let size = Self.movieSize(width: settings.width)
        let name = "\(D.self) \(Self.name(of: run))"
        let movie =
            settings.formats.contains(.mov)
            ? try MovieWriter(
                url: settings.folder.appending(path: "\(name).mov"),
                width: size.width,
                height: size.height,
                fps: settings.fps
            ) : nil
        let frames = settings.formats.contains(.gif) ? try FrameFolder() : nil
        defer { frames?.remove() }

        let capture = Self.capture(
            window: window,
            slide: self.slide.convert(self.slide.bounds, to: nil),
            into: ([movie, frames] as [(any FrameSink)?]).compactMap { $0 },
            every: .seconds(1) / settings.fps
        )

        // Played out once the run's last slide is at its last click.
        let last = run.upperBound - 1
        var isPlayedOut: Bool {
            controller.slideNumber == last && controller.currentClick == controller.totalClicks
        }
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

        capture.cancel()
        let taken = try await capture.value

        var outputs: [Output] = []
        if let movie {
            outputs.append(Output(url: movie.url, frames: movie.frames, taken: taken))
        }
        if let frames {
            let sequence = frames.frames(atFPS: settings.fps)
            let url = settings.folder.appending(path: "\(name).gif")
            let clock = ContinuousClock()
            let start = clock.now
            try await Gifski.makeGif(from: sequence, fps: settings.fps, to: url)
            outputs.append(Output(url: url, frames: sequence.count, taken: taken, making: clock.now - start))
        }
        return outputs
    }

    /// Goes to the start of the slide at `index`, even the one it is on.
    func go(to index: Int) {
        if controller.slideNumber == index {
            while controller.currentClick > 0 {
                controller.backward()
            }
        }
        else {
            controller.randomAccess(slideNumber: index)
        }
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

/// A file written, and how it went.
struct Output: CustomStringConvertible {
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

    var description: String {
        let seconds = taken.duration / .seconds(1)
        let rate = Double(taken.frames) / seconds
        let size = Self.size(of: url)
        var line = "\(url.path) — \(frames) frames, \(String(format: "%.1f", seconds)) s"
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
