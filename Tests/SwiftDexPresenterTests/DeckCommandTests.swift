import SwiftUI
import XCTest

@testable import SwiftDexPresenter

@MainActor
final class DeckCommandTests: XCTestCase {
    /// A talk with its slides showing.
    private var presenting: Talk? {
        Talk()
    }

    /// A talk with its overview open.
    private var browsing: Talk? {
        let talk = Talk()
        talk.isOverviewPresented = true
        return talk
    }

    /// A talk with a demo chosen, not shown.
    private var connected: Talk? {
        Talk(demos: chosen)
    }

    /// A talk showing its demo.
    private var demoing: Talk? {
        let talk = Talk(demos: chosen)
        talk.isDemoPresented = true
        return talk
    }

    private var chosen = DemoStand(sources: [])

    override func setUp() async throws {
        chosen = DemoStand(sources: [])
        await chosen.choose(FakeDemo("demo"))
    }

    /// A preview: no talk, so no overview.
    private let previewing: Talk? = nil

    private func command(
        _ key: KeyEquivalent,
        _ modifiers: EventModifiers = [],
        isRepeat: Bool = false,
        in talk: Talk?
    ) -> DeckCommand? {
        DeckCommand.command(for: key, modifiers: modifiers, isRepeat: isRepeat, talk: talk)
    }

    func test_arrows_stepTheTalk() {
        XCTAssertEqual(command(.rightArrow, in: presenting), .forward)
        XCTAssertEqual(command(.leftArrow, in: presenting), .backward)
    }

    func test_arrows_repeatWhileHeld() {
        XCTAssertEqual(command(.rightArrow, isRepeat: true, in: presenting), .forward)
    }

    func test_arrows_comeWithTheFunctionModifier() {
        // AppKit marks arrow keys as function and keypad keys; they are still
        // plain arrows.
        XCTAssertEqual(command(.rightArrow, [.function, .numericPad], in: presenting), .forward)
    }

    func test_arrows_doNothingWhileTheOverviewIsOpen() {
        XCTAssertNil(command(.rightArrow, in: browsing))
        XCTAssertNil(command(.leftArrow, in: browsing))
    }

    func test_g_togglesTheOverview_once() {
        XCTAssertEqual(command("g", in: presenting), .toggleOverview)
        XCTAssertEqual(command("g", in: browsing), .toggleOverview)
        XCTAssertNil(command("g", isRepeat: true, in: presenting))
    }

    func test_g_doesNothing_withoutAnOverview() {
        // A preview has none.
        XCTAssertNil(command("g", in: previewing))
        XCTAssertEqual(command(.rightArrow, in: previewing), .forward)
    }

    func test_escape_closesTheOverview() {
        XCTAssertEqual(command(.escape, in: browsing), .closeOverview)
        XCTAssertNil(command(.escape, isRepeat: true, in: browsing))
    }

    func test_escape_isLeftToTheSlideWhilePresenting() {
        // A camera the presenter has moved takes Escape itself, as the view
        // that holds the focus.
        XCTAssertNil(command(.escape, in: presenting))
    }

    func test_modifiedKeys_areNeverCommands() {
        for modifier: EventModifiers in [.command, .option, .control, .shift] {
            XCTAssertNil(command(.rightArrow, modifier, in: presenting))
            XCTAssertNil(command("g", modifier, in: presenting))
        }
    }

    func test_s_togglesTheDemo_once() {
        XCTAssertEqual(command("s", in: connected), .toggleDemo)
        XCTAssertEqual(command("s", in: demoing), .toggleDemo)
        XCTAssertNil(command("s", isRepeat: true, in: connected))
    }

    func test_s_doesNothing_withNoDemoChosen() {
        XCTAssertNil(command("s", in: presenting))
        XCTAssertNil(command("s", in: previewing))
    }

    func test_s_putsAwayTheDemo_evenOnceItHasGone() {
        let gone = Talk(demos: DemoStand(sources: []))
        gone.isDemoPresented = true
        XCTAssertEqual(command("s", in: gone), .toggleDemo)
    }

    func test_s_doesNothing_whileTheOverviewIsOpen() {
        let talk = Talk(demos: chosen)
        talk.isOverviewPresented = true
        XCTAssertNil(command("s", in: talk))
    }

    func test_aDemo_stopsTheTalkStepping() {
        XCTAssertNil(command(.rightArrow, in: demoing))
        XCTAssertNil(command(.leftArrow, in: demoing))
        XCTAssertNil(command("g", in: demoing))
    }

    func test_escape_closesTheDemo() {
        XCTAssertEqual(command(.escape, in: demoing), .closeDemo)
        XCTAssertNil(command(.escape, isRepeat: true, in: demoing))
    }

    func test_otherKeys_areLeftAlone() {
        XCTAssertNil(command("a", in: presenting))
        XCTAssertNil(command(.space, in: presenting))
    }
}
