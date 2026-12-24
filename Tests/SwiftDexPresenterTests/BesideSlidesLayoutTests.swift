import CoreGraphics
import XCTest

@testable import SwiftDexPresenter

final class BesideSlidesLayoutTests: XCTestCase {
    func test_theSlidesAndTheDemo_haveHalfEach() {
        let viewport = CGSize(width: 1600, height: 900)
        let layout = BesideSlidesLayout(viewport: viewport)
        XCTAssertEqual(layout.slides.width, layout.column.width, accuracy: 0.001)
        XCTAssertLessThan(layout.slides.maxX, viewport.width / 2)
        XCTAssertGreaterThan(layout.column.minX, viewport.width / 2)
    }
}
