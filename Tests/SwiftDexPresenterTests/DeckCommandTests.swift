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

    func test_otherKeys_areLeftAlone() {
        XCTAssertNil(command("a", in: presenting))
        XCTAssertNil(command(.space, in: presenting))
    }
}
