import Foundation

/// Makes gifs from frames with gifski, a tool installed outside the app.
///
/// A gif holds 256 colours a frame, and how well they are chosen decides how
/// it looks. gifski chooses them afresh for each frame while keeping them
/// from flickering between frames, so photos and video keep their colour —
/// where one palette for the whole gif, as ffmpeg makes, turns them dull and
/// grainy. It is not a Swift package, so it cannot be a dependency, and is
/// looked for where Homebrew puts it.
enum Gifski {
    /// How to install it, for when it is not there.
    static let installation = "brew install gifski"

    /// Where it is, if it is installed.
    static var executable: URL? {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        // An app opened from the Finder has a PATH without Homebrew in it.
        let folders = path.split(separator: ":").map(String.init) + ["/opt/homebrew/bin", "/usr/local/bin"]
        return
            folders
            .map { URL(filePath: $0).appending(path: "gifski") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    struct Failure: Error, CustomStringConvertible {
        var description: String
    }

    /// Makes a gif at `output` showing `frames` one after another at `fps`
    /// frames a second, looping forever.
    ///
    /// `width` is how wide the frames are, in pixels, and so the gif. gifski
    /// makes large frames smaller unless it is told.
    static func makeGif(from frames: [URL], width: Int, fps: Int, to output: URL) async throws {
        guard let executable else {
            throw Failure(description: "gifski is not installed: \(installation)")
        }
        try? FileManager.default.removeItem(at: output)

        let process = Process()
        process.executableURL = executable
        // Frames that repeat are named again; gifski shows them as one, for
        // as long as they last.
        process.arguments =
            ["--quiet", "--width", "\(width)", "--fps", "\(fps)", "--quality", "100", "--output", output.path]
            + frames.map(\.path)
        let errors = Pipe()
        process.standardError = errors
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            process.terminationHandler = { _ in
                continuation.resume()
            }
            do {
                try process.run()
            }
            catch {
                continuation.resume(throwing: error)
            }
        }
        if process.terminationStatus != 0 {
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw Failure(description: "gifski failed: \(message)")
        }
    }
}
