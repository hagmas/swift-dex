import CryptoKit
import XCTest

@testable import SwiftDexAndroid

final class ScrcpyTests: XCTestCase {
    /// The checksum in `SHA256SUMS.txt` of scrcpy's release 5.2, so that what
    /// is here is told to be what scrcpy released.
    func test_theServer_isAsScrcpyReleasedIt() throws {
        let server = try Data(contentsOf: XCTUnwrap(ScrcpyConnection.server))

        XCTAssertEqual(ScrcpyConnection.version, "5.2")
        XCTAssertEqual(
            SHA256.hash(data: server).map { String(format: "%02x", $0) }.joined(),
            "24c077cb675b72adfa759e9d46a561585201a999fba172e196de85c71aae7e56"
        )
    }

    func test_theServersLicense_isBesideIt() throws {
        let license = try XCTUnwrap(ScrcpyConnection.server).deletingLastPathComponent().appending(path: "LICENSE")

        XCTAssertTrue(try String(contentsOf: license, encoding: .utf8).contains("Apache License"))
    }

    func test_header_ofASize() {
        let header = ScrcpyMessages.Header([0x80, 0, 0, 0, 0, 0, 4, 56, 0, 0, 9, 120])

        XCTAssertEqual(header, .size(CGSize(width: 1080, height: 2424)))
    }

    func test_header_ofVideo() {
        let configuration = ScrcpyMessages.Header([0x40, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 32])
        let picture = ScrcpyMessages.Header([0x20, 0, 0, 0, 0, 0, 0, 9, 0, 1, 0, 0])

        XCTAssertEqual(configuration, .video(bytes: 32, isConfiguration: true))
        XCTAssertEqual(picture, .video(bytes: 65536, isConfiguration: false))
    }

    func test_touch_isAFingerAtAPixel() {
        let message = ScrcpyMessages.touch(
            .down,
            at: CGPoint(x: 0.5, y: 0.25),
            screenSize: CGSize(width: 1080, height: 2424)
        )

        XCTAssertEqual(
            [UInt8](message),
            [2, 0] + [255, 255, 255, 255, 255, 255, 255, 254] + [0, 0, 2, 28] + [0, 0, 2, 94]
                + [4, 56, 9, 120] + [255, 255] + [UInt8](repeating: 0, count: 8)
        )
    }

    func test_touch_atTheFarEdge_isOnTheLastPixel() {
        let message = [UInt8](
            ScrcpyMessages.touch(.up, at: CGPoint(x: 1, y: 1), screenSize: CGSize(width: 1080, height: 2424))
        )

        XCTAssertEqual(Array(message[10..<18]), [0, 0, 4, 55, 0, 0, 9, 119])
        // No longer pressed.
        XCTAssertEqual(Array(message[22..<24]), [0, 0])
    }

    func test_aKey_isPressedAndLetGoOf() {
        let once: [UInt8] = [0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0]

        XCTAssertEqual([UInt8](ScrcpyMessages.press(.home)), [0, 0] + once + [0, 1] + once)
        XCTAssertEqual(ScrcpyMessages.press(.back)[5], 4)
    }

    func test_units_areBetweenTheMarks_longOrShort() {
        let units = VideoDecoder.units(in: [0, 0, 0, 1, 7, 8, 0, 0, 1, 9, 0, 0, 0, 1, 5])

        XCTAssertEqual(units.map(Array.init), [[7, 8], [9], [5]])
        XCTAssertTrue(VideoDecoder.units(in: []).isEmpty)
    }
}
