import SwiftDex
import SwiftUI
import XCTest

@testable import SwiftDexExport

@MainActor
final class MovieSizeTests: XCTestCase {
    /// A width that gives an odd height is rounded to an even one, for the
    /// encoder.
    func testMoviesAreEven() {
        XCTAssert(Recorder<WideDeck>.movieSize(width: 1920) == (1920, 1080))
        XCTAssert(Recorder<WideDeck>.movieSize(width: 1200) == (1200, 676))
    }

    /// Whatever the rounding does, the slide leaves no gap at the edges, and
    /// loses hardly anything past them.
    func testASlideCoversItsMovie() {
        for width in 200...2000 {
            let movie = Recorder<WideDeck>.movieSize(width: width)
            let size = CGSize(width: movie.width, height: movie.height)
            let slide = Recorder<WideDeck>.slideSize(covering: size)
            XCTAssertGreaterThanOrEqual(slide.width, size.width - 0.001)
            XCTAssertGreaterThanOrEqual(slide.height, size.height - 0.001)
            XCTAssertLessThan(slide.width, size.width + 2)
            XCTAssertLessThan(slide.height, size.height + 2)
            XCTAssertEqual(slide.width / slide.height, 16 / 9, accuracy: 0.0001)
        }
    }
}

private struct WideDeck: Deck {
    var title: String { "Wide" }
    var flow: some Flow { Blank() }
}

private struct Blank: Slide {
    var content: some View { Color.clear }
}
