import SwiftUI
import XCTest

@testable import SwiftDex

@MainActor
final class SlideSnapshotTests: XCTestCase {
    /// The colour at the middle of the slide `controller` is on, as a snapshot
    /// draws it.
    private func middle(of controller: DeckController<SquareDeck>) throws -> (red: Double, green: Double, blue: Double) {
        let renderer = ImageRenderer(content: SlideSnapshot(controller: controller))
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        XCTAssertEqual(image.width, 200)
        XCTAssertEqual(image.height, 100)

        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(
            CGContext(
                data: &pixel,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        // The 1×1 context sees the image's middle pixel.
        context.draw(image, in: CGRect(x: -100, y: -50, width: 200, height: 100))
        return (Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255)
    }

    func test_drawsTheSlideAtItsCurrentClick() throws {
        let controller = DeckController(deck: SquareDeck())

        // Before the click, the square has yet to fade in: the background shows.
        let before = try middle(of: controller)
        XCTAssertGreaterThan(before.green, 0.9)

        controller.forward()
        let after = try middle(of: controller)
        XCTAssertGreaterThan(after.red, 0.9)
        XCTAssertLessThan(after.green, 0.1)
    }

    func test_drawingLeavesTheControllerAsItWas() throws {
        let controller = DeckController(deck: SquareDeck())
        controller.forward()
        let state = controller.state

        _ = try middle(of: controller)

        XCTAssertEqual(controller.state, state)
    }
}

/// One small slide: a red square that fades in on the first click.
private struct SquareDeck: Deck {
    let title = "SquareDeck"

    struct Style: DeckStyle {
        static var slideSize: CGSize {
            CGSize(width: 200, height: 100)
        }
    }

    static var deckStyle: DeckStyle.Type {
        Style.self
    }

    var flow: some Flow {
        SquareSlide()
    }
}

private struct SquareSlide: Slide {
    var content: some View {
        Element(.element(0)) {
            Color(red: 1, green: 0, blue: 0)
        }
    }

    var background: some View {
        Color.white
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Apply(.fade, to: .element(0))
    }
}
