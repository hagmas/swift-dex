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

    func test_s_showsAndHidesTheDemo() {
        let session = DeckSession(deck: TwoSlides())
        let talk = Talk(demos: session.demos)

        DeckCommand.toggleDemo.perform(on: session.controller, in: talk)
        XCTAssertTrue(talk.isDemoPresented)
        XCTAssertTrue(talk.coversSlides)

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
