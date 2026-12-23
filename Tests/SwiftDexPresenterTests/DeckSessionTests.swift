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

    func test_aPreview_hasNoTalk() {
        let session = DeckSession(deck: TwoSlides())

        XCTAssertFalse(session.isPlaying)
        XCTAssertNil(session.talk)
    }

    func test_play_startsATalk_withItsOverviewShut() {
        let session = DeckSession(deck: TwoSlides())

        session.play()

        XCTAssertEqual(session.talk?.isOverviewPresented, false)
    }

    func test_play_startsATalk_withTheSimulatorHidden() {
        let session = DeckSession(deck: TwoSlides())
        session.play()
        session.talk?.isSimulatorPresented = true
        session.end()

        session.play()

        XCTAssertEqual(session.talk?.isSimulatorPresented, false)
    }

    func test_aTalk_showsTheSessionsSimulator() {
        let session = DeckSession(deck: TwoSlides())

        session.play()

        XCTAssertTrue(session.talk?.simulator === session.simulator)
    }

    func test_aSession_startsWithNoSimulatorConnected() {
        let session = DeckSession(deck: TwoSlides())

        XCTAssertNil(session.simulator.device)
        XCTAssertNil(session.simulator.connected)
    }

    func test_play_startsTheTalksClock() {
        let session = DeckSession(deck: TwoSlides())
        let before = Date.now

        session.play()

        let startedAt = try? XCTUnwrap(session.talk?.startedAt)
        XCTAssertNotNil(startedAt)
        XCTAssertGreaterThanOrEqual(startedAt ?? .distantPast, before)
        XCTAssertLessThanOrEqual(startedAt ?? .distantFuture, .now)
    }

    func test_end_leavesThePreviewWhereTheTalkEnded_andNothingOfTheTalk() {
        let session = DeckSession(deck: TwoSlides())
        session.play()
        session.controller.forward()
        session.controller.forward()
        session.talk?.isOverviewPresented = true

        session.end()

        XCTAssertFalse(session.isPlaying)
        XCTAssertNil(session.talk)
        XCTAssertEqual(session.controller.slideNumber, 1)

        // The next talk starts with its overview shut, and its own clock.
        let ended = Date.now
        session.play()
        XCTAssertEqual(session.talk?.isOverviewPresented, false)
        XCTAssertGreaterThanOrEqual(session.talk?.startedAt ?? .distantPast, ended)
    }
}

/// A deck of a slide with no clicks, then one with a click: shared by the
/// presenter's tests.
struct TwoSlides: Deck {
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
