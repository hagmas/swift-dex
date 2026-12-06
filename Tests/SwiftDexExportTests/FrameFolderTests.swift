import CoreGraphics
import XCTest

@testable import SwiftDexExport

final class FrameFolderTests: XCTestCase {
    private var folder: FrameFolder!

    override func setUpWithError() throws {
        folder = try FrameFolder()
    }

    override func tearDown() {
        folder.remove()
    }

    private func image() throws -> CGImage {
        let context = try XCTUnwrap(
            CGContext(
                data: nil,
                width: 4,
                height: 4,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        return try XCTUnwrap(context.makeImage())
    }

    private func names(_ frames: [URL]) -> [String] {
        frames.map(\.lastPathComponent)
    }

    /// Frames are written as PNGs, numbered in the order they were taken.
    func testFramesAreWritten() async throws {
        let image = try image()
        folder.append(image, at: .zero)
        folder.append(image, at: .milliseconds(40))
        try await folder.finish(at: .milliseconds(80))

        let written = try FileManager.default.contentsOfDirectory(atPath: folder.url.path).sorted()
        XCTAssertEqual(written, ["00000.png", "00001.png"])
    }

    /// Taken unevenly, frames are shown evenly: each moment shows the last
    /// frame taken by then, repeated where capturing fell behind and passed
    /// over where it ran ahead.
    func testFramesAreEvenedOut() async throws {
        let image = try image()
        for milliseconds in [0, 10, 20, 250, 260] {
            folder.append(image, at: .milliseconds(milliseconds))
        }
        try await folder.finish(at: .milliseconds(400))

        // At 10 fps: 0, 100, 200, 300 ms.
        XCTAssertEqual(
            names(folder.frames(atFPS: 10)),
            ["00000.png", "00002.png", "00002.png", "00004.png"]
        )
    }

    func testNothingTakenShowsNothing() async throws {
        try await folder.finish(at: .seconds(1))
        XCTAssertEqual(folder.frames(atFPS: 30), [])
    }

    func testRemoveTakesTheFolderAway() throws {
        folder.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.url.path))
    }
}
