import SwiftUI
import XCTest

@testable import SwiftDexPresenter

final class DeckCommandTests: XCTestCase {
    private let presenting = DeckCommand.Context(isOverviewPresented: false)
    private let browsing = DeckCommand.Context(isOverviewPresented: true)
    private let typing = DeckCommand.Context(isOverviewPresented: false, isTyping: true)

    private func command(
        _ key: KeyEquivalent,
        _ modifiers: EventModifiers = [],
        isRepeat: Bool = false,
        in context: DeckCommand.Context
    ) -> DeckCommand? {
        DeckCommand.command(for: key, modifiers: modifiers, isRepeat: isRepeat, in: context)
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
        let previewing = DeckCommand.Context(isOverviewPresented: false, hasOverview: false)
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

    func test_noKey_isACommand_whileSomethingIsTypedIn() {
        for key: KeyEquivalent in [.rightArrow, .leftArrow, "g", .escape] {
            XCTAssertNil(command(key, in: typing))
        }
        let typingOverOverview = DeckCommand.Context(isOverviewPresented: true, isTyping: true)
        XCTAssertNil(command(.escape, in: typingOverOverview))
    }

    func test_otherKeys_areLeftAlone() {
        XCTAssertNil(command("a", in: presenting))
        XCTAssertNil(command(.space, in: presenting))
    }
}
