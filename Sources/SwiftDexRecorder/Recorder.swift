import AppKit
import SwiftDex

/// Plays slides one click after another in a window and records the window
/// as they play.
@MainActor
struct Recorder<D: Deck> {
    let deck: D
    let controller: DeckController
    /// A view just where the slide is, in the window that shows it.
    let slide: NSView
    let settings: RecordingSettings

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
        guard WindowCapture.isAvailable else {
            print("This macOS offers no way to capture a window, so nothing can be recorded")
            return false
        }
        let slides = settings.allSlides ? Array(1...controller.slideCount) : settings.slides
        if let missing = slides.first(where: { $0 > controller.slideCount }) {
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

        for slide in slides {
            do {
                let movie = try await record(slide: slide)
                print(movie)
            }
            catch {
                print("Could not record slide \(slide): \(error)")
                return false
            }
        }
        return true
    }

    /// Records the slide numbered `slide` from 1, from where it starts to its
    /// last click played out.
    private func record(slide: Int) async throws -> Movie {
        go(to: slide - 1)
        // Long enough for the slide to be drawn before it is recorded.
        try await Task.sleep(for: .seconds(0.5))

        let size = Self.movieSize(width: settings.width)
        let url = settings.folder.appending(path: "\(D.self) slide \(slide).mov")
        guard let window = self.slide.window else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "The window is gone"])
        }
        let capture = Self.capture(
            window: window,
            slide: self.slide.convert(self.slide.bounds, to: nil),
            into: try MovieWriter(url: url, width: size.width, height: size.height, fps: settings.fps),
            every: .seconds(1) / settings.fps
        )

        try await Task.sleep(for: settings.lead)
        if controller.currentClick < controller.totalClicks {
            while controller.currentClick < controller.totalClicks {
                controller.forward()
                let isLast = controller.currentClick == controller.totalClicks
                try await Task.sleep(for: isLast ? settings.tail : settings.interval)
            }
        }
        else {
            try await Task.sleep(for: settings.tail)
        }

        capture.cancel()
        return try await capture.value
    }

    /// Goes to the start of the slide at `index`, even the one it is on.
    private func go(to index: Int) {
        if controller.slideNumber == index {
            while controller.currentClick > 0 {
                controller.backward()
            }
        }
        else {
            controller.randomAccess(slideNumber: index)
        }
    }

    /// Captures the part of `window` that `slide` covers, writing it to
    /// `writer` until cancelled.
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
        into writer: sending MovieWriter,
        every interval: Duration
    ) -> Task<Movie, any Error> {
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
            var missed = 0
            while !Task.isCancelled {
                if let image = WindowCapture.image(ofWindow: number, width: width, in: slide) {
                    writer.append(image, at: clock.now - start)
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
            try await writer.finish(at: duration)
            if writer.frames == 0 {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "No frame could be captured"])
            }
            return Movie(url: writer.url, frames: writer.frames, duration: duration, missed: missed)
        }
    }
}

/// A movie written, and how it went.
struct Movie: CustomStringConvertible, Sendable {
    let url: URL
    let frames: Int
    let duration: Duration
    /// Captures the window gave nothing for.
    let missed: Int

    var description: String {
        let seconds = duration / .seconds(1)
        let rate = Double(frames) / seconds
        var line = "\(url.path) — \(frames) frames in \(String(format: "%.1f", seconds)) s, \(String(format: "%.1f", rate)) fps"
        if missed > 0 {
            line += ", \(missed) captures failed"
        }
        return line
    }
}
