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

    /// A talk with a simulator connected, not shown.
    private var connected: Talk? {
        Talk(simulator: Self.connectedLink())
    }

    /// A talk showing its simulator over the slides.
    private var demoing: Talk? {
        let talk = Talk(simulator: Self.connectedLink())
        talk.isSimulatorPresented = true
        return talk
    }

    private static func connectedLink() -> SimulatorLink {
        let link = SimulatorLink()
        link.device = SimulatorDevice(id: "demo", name: "iPhone", runtimeName: "iOS")
        return link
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

    func test_s_togglesTheSimulator_once() {
        XCTAssertEqual(command("s", in: connected), .toggleSimulator)
        XCTAssertEqual(command("s", in: demoing), .toggleSimulator)
        XCTAssertNil(command("s", isRepeat: true, in: connected))
    }

    func test_s_doesNothing_withNoSimulatorConnected() {
        XCTAssertNil(command("s", in: presenting))
        XCTAssertNil(command("s", in: previewing))
    }

    func test_s_putsAwayTheSimulator_evenOnceItHasGone() {
        let gone = Talk(simulator: SimulatorLink())
        gone.isSimulatorPresented = true
        XCTAssertEqual(command("s", in: gone), .toggleSimulator)
    }

    func test_s_doesNothing_whileTheOverviewIsOpen() {
        let talk = Talk(simulator: Self.connectedLink())
        talk.isOverviewPresented = true
        XCTAssertNil(command("s", in: talk))
    }

    func test_theSimulator_stopsTheTalkStepping() {
        XCTAssertNil(command(.rightArrow, in: demoing))
        XCTAssertNil(command(.leftArrow, in: demoing))
        XCTAssertNil(command("g", in: demoing))
    }

    func test_escape_closesTheSimulator() {
        XCTAssertEqual(command(.escape, in: demoing), .closeSimulator)
        XCTAssertNil(command(.escape, isRepeat: true, in: demoing))
    }

    func test_otherKeys_areLeftAlone() {
        XCTAssertNil(command("a", in: presenting))
        XCTAssertNil(command(.space, in: presenting))
    }
}
