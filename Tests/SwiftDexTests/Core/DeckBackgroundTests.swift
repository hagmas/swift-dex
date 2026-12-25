import SwiftUI
import XCTest

@testable import SwiftDex

@MainActor
final class DeckBackgroundTests: XCTestCase {
    func test_progressRunsFromTheFirstSlideToTheLast() {
        XCTAssertEqual(DeckPosition(slideNumber: 0, slideCount: 5).progress, 0)
        XCTAssertEqual(DeckPosition(slideNumber: 2, slideCount: 5).progress, 0.5)
        XCTAssertEqual(DeckPosition(slideNumber: 4, slideCount: 5).progress, 1)
    }

    func test_progressOfADeckOfOneSlideIsItsStart() {
        XCTAssertEqual(DeckPosition(slideNumber: 0, slideCount: 1).progress, 0)
    }

    func test_theBackgroundIsDrawnForTheSlideOverIt() throws {
        let controller = DeckController(deck: FadingDeck())

        XCTAssertLessThan(try red(of: SlideSnapshot(controller: controller)), 0.1)
        controller.randomAccess(slideNumber: 1)
        XCTAssertGreaterThan(try red(of: SlideSnapshot(controller: controller)), 0.9)
    }

    /// How red the middle of the view is, from 0 to 1.
    private func red(of view: some View) throws -> Double {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        let color = try XCTUnwrap(
            NSBitmapImageRep(cgImage: image)
                .colorAt(x: image.width / 2, y: image.height / 2)?
                .usingColorSpace(.sRGB)
        )
        return color.redComponent
    }
}

/// Two empty slides, over black that is red by the last.
private struct FadingDeck: Deck {
    let title = "FadingDeck"

    struct Style: DeckStyle {
        static var slideSize: CGSize {
            CGSize(width: 200, height: 100)
        }
    }

    static var deckStyle: DeckStyle.Type {
        Style.self
    }

    var flow: some Flow {
        EmptySlide().next(EmptySlide())
    }

    func background(at position: DeckPosition) -> some View {
        Color(red: position.progress, green: 0, blue: 0)
    }
}

private struct EmptySlide: Slide {
    var content: some View {
        Color.clear
    }
}
