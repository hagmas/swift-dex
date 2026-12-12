import SwiftUI
import XCTest

@testable import SwiftDexPresenter

final class DeckCommandTests: XCTestCase {
    private let presenting = DeckCommand.Context(isOverviewPresented: false, isCameraOffScript: false)
    private let browsing = DeckCommand.Context(isOverviewPresented: true, isCameraOffScript: false)
    private let cameraMoved = DeckCommand.Context(isOverviewPresented: false, isCameraOffScript: true)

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

    func test_escape_closesTheOverviewFirst() {
        let both = DeckCommand.Context(isOverviewPresented: true, isCameraOffScript: true)
        XCTAssertEqual(command(.escape, in: both), .closeOverview)
    }

    func test_escape_returnsAMovedCamera() {
        XCTAssertEqual(command(.escape, in: cameraMoved), .returnCameraToScript)
    }

    func test_escape_isLeftAloneWhenThereIsNothingToUndo() {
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
