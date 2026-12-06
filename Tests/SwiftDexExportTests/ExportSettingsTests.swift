import XCTest

@testable import SwiftDexExport

final class ExportSettingsTests: XCTestCase {
    private func settings(_ arguments: String...) throws -> ExportSettings {
        try ExportSettings(arguments: ["Exporter"] + arguments)
    }

    func testNothingGivenRecordsNothing() throws {
        let settings = try settings()
        XCTAssertFalse(settings.asksToExport)
        XCTAssertEqual(settings, ExportSettings())
    }

    func testSlidesAreReadFromCommasAndRepeats() throws {
        let settings = try settings("--slide", "3,5", "--slide", "9")
        XCTAssertEqual(settings.slides, [3, 5, 9])
        XCTAssertTrue(settings.asksToExport)
    }

    func testAllSlides() throws {
        let settings = try settings("--slide", "all")
        XCTAssertTrue(settings.allSlides)
        XCTAssertTrue(settings.asksToExport)
    }

    func testEverythingElse() throws {
        let settings = try ExportSettings(
            arguments: "Exporter --width 1280 --fps 24 --lead 0 --interval 2 --tail 0.5 --output Movies"
                .split(separator: " ").map(String.init)
        )
        XCTAssertEqual(settings.width, 1280)
        XCTAssertEqual(settings.fps, 24)
        XCTAssertEqual(settings.lead, .zero)
        XCTAssertEqual(settings.interval, .seconds(2))
        XCTAssertEqual(settings.tail, .seconds(0.5))
        XCTAssertEqual(settings.folder.lastPathComponent, "Movies")
    }

    /// Xcode passes arguments of its own to an app it runs.
    func testUnknownArgumentsArePassedOver() throws {
        let settings = try settings("-NSDocumentRevisionsDebugMode", "YES", "--slide", "2")
        XCTAssertEqual(settings.slides, [2])
    }

    func testWhatCannotBeReadIsRefused() {
        XCTAssertThrowsError(try settings("--slide", "0"))
        XCTAssertThrowsError(try settings("--slide", "two"))
        XCTAssertThrowsError(try settings("--width", "-5"))
        XCTAssertThrowsError(try settings("--lead", "soon"))
        XCTAssertThrowsError(try settings("--fps"))
    }
}
