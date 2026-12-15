import SwiftDex
import SwiftUI
import XCTest

@testable import SwiftDexPresenter

@MainActor
final class DeckSessionTests: XCTestCase {
    func test_play_startsAtTheBeginningOfTheSlideThePreviewIsOn() {
        let session = DeckSession(deck: TwoSlides())
        session.controller.randomAccess(slideNumber: 1)
        session.controller.forward()
        XCTAssertEqual(session.controller.currentClick, 1)

        session.play()

        XCTAssertTrue(session.isPlaying)
        XCTAssertEqual(session.controller.slideNumber, 1)
        XCTAssertEqual(session.controller.currentClick, 0)
    }

    func test_play_shutsTheOverview() {
        let session = DeckSession(deck: TwoSlides())
        session.controller.toggleOverview()

        session.play()

        XCTAssertFalse(session.controller.isOverviewPresented)
    }

    func test_end_leavesThePreviewWhereTheTalkEnded_withTheOverviewShut() {
        let session = DeckSession(deck: TwoSlides())
        session.play()
        session.controller.forward()
        session.controller.forward()
        session.controller.toggleOverview()

        session.end()

        XCTAssertFalse(session.isPlaying)
        XCTAssertEqual(session.controller.slideNumber, 1)
        XCTAssertFalse(session.controller.isOverviewPresented)
    }
}

private struct TwoSlides: Deck {
    let title = "TwoSlides"

    var flow: some Flow {
        Plain()
            .next(Stepped())
    }
}

private struct Plain: Slide {
    var content: some View {
        Text("One")
    }
}

private struct Stepped: Slide {
    var content: some View {
        Element(.element(0)) {
            Text("Two")
        }
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Apply(.fade, to: .element(0))
        Apply(.appear, to: .element(0))
    }
}
