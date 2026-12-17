import XCTest

@testable import SwiftDexPresenter

final class ClockPaneTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    func test_elapsed_isMinutesAndSeconds_underAnHour() {
        XCTAssertEqual(ClockPane.elapsed(from: start, to: start), "0:00")
        XCTAssertEqual(ClockPane.elapsed(from: start, to: start + 65.9), "1:05")
        XCTAssertEqual(ClockPane.elapsed(from: start, to: start + 3599), "59:59")
    }

    func test_elapsed_takesInHours_fromAnHour() {
        XCTAssertEqual(ClockPane.elapsed(from: start, to: start + 3600), "1:00:00")
        XCTAssertEqual(ClockPane.elapsed(from: start, to: start + 3723), "1:02:03")
    }

    func test_elapsed_isNothing_beforeTheStart() {
        XCTAssertEqual(ClockPane.elapsed(from: start, to: start - 5), "0:00")
    }
}
