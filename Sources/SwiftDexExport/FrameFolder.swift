import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Somewhere captured frames go, as they are taken.
///
/// A sink is handed from one task to another, never shared between them:
/// filled while a slide is captured, then read once capturing is over and
/// awaited. Hence `@unchecked Sendable` on each.
protocol FrameSink: AnyObject, Sendable {
    /// Takes `image`, captured `time` after recording began.
    func append(_ image: CGImage, at time: Duration)

    /// Ends the recording at `end`.
    func finish(at end: Duration) async throws
}

extension MovieWriter: FrameSink, @unchecked Sendable {}

/// Writes captured frames to a folder of PNGs, remembering when each was
/// taken: what a gif is made from.
///
/// PNG keeps every colour as captured, so a gif's palette is chosen from the
/// slide itself rather than from a movie's smeared approximation of it.
/// Frames are converted to sRGB, as the tools that make gifs read them, and
/// written on other threads, so capturing goes on at its own pace.
final class FrameFolder: FrameSink, @unchecked Sendable {
    let url: URL

    /// When each frame was taken, in the order they were.
    private(set) var times: [Duration] = []

    /// How long the recording lasted.
    private(set) var duration: Duration = .zero

    private let writing = DispatchGroup()

    /// A new, empty folder of frames among the temporary files.
    init() throws {
        url = FileManager.default.temporaryDirectory.appending(
            path: "SwiftDexExport \(UUID().uuidString)",
            directoryHint: .isDirectory
        )
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func append(_ image: CGImage, at time: Duration) {
        let file = self.file(times.count)
        times.append(time)
        DispatchQueue.global(qos: .userInitiated).async(group: writing) {
            Self.writePNG(image, to: file)
        }
    }

    func finish(at end: Duration) async throws {
        duration = end
        await withCheckedContinuation { continuation in
            writing.notify(queue: .global()) {
                continuation.resume()
            }
        }
    }

    /// The frames to show one after another at `fps` frames a second: for
    /// each moment, the last frame taken by then.
    ///
    /// Frames are taken unevenly, and a gif's tools want them evenly; a frame
    /// repeats where capturing fell behind, and one is passed over where it
    /// ran ahead.
    func frames(atFPS fps: Int) -> [URL] {
        guard !times.isEmpty else {
            return []
        }
        let count = max(1, Int((duration / .seconds(1) * Double(fps)).rounded()))
        var frames: [URL] = []
        var index = 0
        for frame in 0..<count {
            let moment = Duration.seconds(1) * frame / fps
            while index + 1 < times.count && times[index + 1] <= moment {
                index += 1
            }
            frames.append(file(index))
        }
        return frames
    }

    /// Removes the folder and every frame in it.
    func remove() {
        try? FileManager.default.removeItem(at: url)
    }

    private func file(_ index: Int) -> URL {
        url.appending(path: String(format: "%05d.png", index))
    }

    private static func writePNG(_ image: CGImage, to file: URL) {
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else {
            return
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard
            let converted = context.makeImage(),
            let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)
        else {
            return
        }
        CGImageDestinationAddImage(destination, converted, nil)
        CGImageDestinationFinalize(destination)
    }
}
