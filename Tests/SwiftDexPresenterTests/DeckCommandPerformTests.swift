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

    func test_s_showsAndHidesTheSimulator() {
        let session = DeckSession(deck: TwoSlides())
        let talk = Talk(simulator: session.simulator)

        DeckCommand.toggleSimulator.perform(on: session.controller, in: talk)
        XCTAssertTrue(talk.isSimulatorPresented)
        XCTAssertTrue(talk.coversSlides)

        DeckCommand.closeSimulator.perform(on: session.controller, in: talk)
        XCTAssertFalse(talk.isSimulatorPresented)
    }

    func test_aTalk_coversItsSlides_whileTheOverviewIsOpen() {
        let talk = Talk()
        XCTAssertFalse(talk.coversSlides)

        talk.isOverviewPresented = true

        XCTAssertTrue(talk.coversSlides)
    }
}
