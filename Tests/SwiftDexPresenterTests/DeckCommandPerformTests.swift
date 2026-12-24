import SwiftDex
import XCTest

@testable import SwiftDexPresenter

/// What a command does to a talk: every change its windows make goes through
/// one.
@MainActor
final class DeckCommandPerformTests: XCTestCase {
    func test_g_opensAndShutsTheTalksOverview() {
        let session = DeckSession(deck: TwoSlides())
        let talk = Talk()

        DeckCommand.toggleOverview.perform(on: session.controller, in: talk)
        XCTAssertTrue(talk.isOverviewPresented)

        DeckCommand.toggleOverview.perform(on: session.controller, in: talk)
        XCTAssertFalse(talk.isOverviewPresented)
    }

    func test_closeOverview_onlyShuts() {
        let session = DeckSession(deck: TwoSlides())
        let talk = Talk()

        DeckCommand.closeOverview.perform(on: session.controller, in: talk)

        XCTAssertFalse(talk.isOverviewPresented)
    }

    func test_stepping_needsNoTalk() {
        let session = DeckSession(deck: TwoSlides())
        session.controller.randomAccess(slideNumber: 1)

        DeckCommand.forward.perform(on: session.controller, in: nil)

        XCTAssertEqual(session.controller.currentClick, 1)
    }

    func test_aNumber_showsItsDemo_inPlaceOfAnother_andHidesIt() {
        let session = DeckSession(deck: TwoSlides())
        let source = FakeSource([FakeDemo("first"), FakeDemo("second")])
        let stand = DemoStand(sources: [source])
        source.demos.forEach { stand.bind($0, of: source) }
        let talk = Talk(demos: stand)

        DeckCommand.toggleDemo(1).perform(on: session.controller, in: talk)
        XCTAssertTrue(talk.isPresenting(stand.bound[0]))
        XCTAssertTrue(talk.coversSlides)

        DeckCommand.toggleDemo(2).perform(on: session.controller, in: talk)
        XCTAssertTrue(talk.isPresenting(stand.bound[1]))
        XCTAssertFalse(talk.isPresenting(stand.bound[0]))

        DeckCommand.toggleDemo(2).perform(on: session.controller, in: talk)
        XCTAssertFalse(talk.isDemoPresented)
        XCTAssertTrue(talk.demo === stand.bound[1], "still drawn as it goes")

        DeckCommand.toggleDemo(1).perform(on: session.controller, in: talk)
        DeckCommand.closeDemo.perform(on: session.controller, in: talk)
        XCTAssertFalse(talk.isDemoPresented)
    }

    func test_aTalk_coversItsSlides_whileTheOverviewIsOpen() {
        let talk = Talk()
        XCTAssertFalse(talk.coversSlides)

        talk.isOverviewPresented = true

        XCTAssertTrue(talk.coversSlides)
    }
}
