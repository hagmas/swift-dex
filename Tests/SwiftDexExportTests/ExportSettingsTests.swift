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
        XCTAssertEqual(settings.runs, [3...3, 5...5, 9...9])
        XCTAssertTrue(settings.asksToExport)
    }

    func testRunsOfSlides() throws {
        XCTAssertEqual(try settings("--slide", "2-4,7").runs, [2...4, 7...7])
        XCTAssertEqual(try settings("--slide", "3-3").runs, [3...3])
        XCTAssertThrowsError(try settings("--slide", "4-2"))
        XCTAssertThrowsError(try settings("--slide", "0-2"))
        XCTAssertThrowsError(try settings("--slide", "2-"))
        XCTAssertThrowsError(try settings("--slide", "-2"))
        XCTAssertThrowsError(try settings("--slide", "1-2-3"))
    }

    /// A PDF alone is of every slide.
    func testAPDFAloneAsksForEverySlide() throws {
        let settings = try settings("--format", "pdf")
        XCTAssertTrue(settings.asksToExport)
        XCTAssertEqual(settings.runs, [])
    }

    func testAllIsNoLongerASlide() {
        XCTAssertThrowsError(try settings("--slide", "all"))
    }

    func testPDFPages() throws {
        XCTAssertEqual(try settings().pdfPages, .last)
        XCTAssertEqual(try settings("--pdf-pages", "clicks").pdfPages, .clicks)
        XCTAssertThrowsError(try settings("--pdf-pages", "every"))
    }

    func testOneFormatAtATime() throws {
        XCTAssertEqual(try settings().format, .mov)
        XCTAssertEqual(try settings("--format", "gif", "--slide", "2").format, .gif)
        XCTAssertEqual(try settings("--format", "pdf").format, .pdf)
        XCTAssertThrowsError(try settings("--format", "mov,gif", "--slide", "2"))
        XCTAssertThrowsError(try settings("--format", "png"))
    }

    /// Movies and gifs are of slides chosen; a PDF is of every slide unless
    /// some are given.
    func testMoviesAndGifsNeedSlides() throws {
        XCTAssertThrowsError(try settings("--format", "mov"))
        XCTAssertThrowsError(try settings("--format", "gif"))
        XCTAssertNoThrow(try settings("--format", "pdf"))
        XCTAssertNoThrow(try settings("--format", "pdf", "--slide", "2-4"))
        // Nothing asked: the exporter opens instead.
        XCTAssertNoThrow(try settings("--width", "960"))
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
        XCTAssertEqual(settings.runs, [2...2])
    }

    func testWhatCannotBeReadIsRefused() {
        XCTAssertThrowsError(try settings("--slide", "0"))
        XCTAssertThrowsError(try settings("--slide", "two"))
        XCTAssertThrowsError(try settings("--width", "-5"))
        XCTAssertThrowsError(try settings("--lead", "soon"))
        XCTAssertThrowsError(try settings("--fps"))
    }
}
