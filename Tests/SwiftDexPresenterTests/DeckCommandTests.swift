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

    /// A talk with a demo on 1 and another on 2, neither shown.
    private var connected: Talk? {
        Talk(demos: stand)
    }

    /// A talk showing the demo on 1.
    private var demoing: Talk? {
        let talk = Talk(demos: stand)
        talk.present(stand.bound[0])
        return talk
    }

    private let source = FakeSource([FakeDemo("first"), FakeDemo("second")])
    private var stand = DemoStand(sources: [])

    override func setUp() async throws {
        stand = DemoStand(sources: [source])
        source.demos.forEach { stand.bind($0, of: source) }
        await stand.settle()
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

    func test_aNumber_togglesTheDemoBoundToIt_once() {
        XCTAssertEqual(command("1", .command, in: connected), .toggleDemo(1))
        XCTAssertEqual(command("1", .command, in: demoing), .toggleDemo(1))
        XCTAssertNil(command("1", .command, isRepeat: true, in: connected))
    }

    func test_anotherNumber_isACommand_whileADemoIsShown() {
        XCTAssertEqual(command("2", .command, in: demoing), .toggleDemo(2))
    }

    func test_aNumber_comesFromTheKeypadToo() {
        XCTAssertEqual(command("1", [.command, .numericPad], in: connected), .toggleDemo(1))
    }

    func test_aNumber_doesNothing_withNothingBoundToIt() {
        XCTAssertNil(command("3", .command, in: connected))
        XCTAssertNil(command("0", .command, in: connected))
        XCTAssertNil(command("1", .command, in: presenting))
        XCTAssertNil(command("1", .command, in: previewing))
    }

    func test_aNumber_putsAwayItsDemo_evenOnceItHasGone_butDoesNotShowIt() async {
        let talk = demoing
        source.found = []
        await stand.refresh()

        XCTAssertEqual(command("1", .command, in: talk), .toggleDemo(1))
        XCTAssertNil(command("2", .command, in: talk))
        XCTAssertNil(command("1", .command, in: connected))
    }

    func test_aNumber_doesNothing_whileTheOverviewIsOpen() {
        let talk = Talk(demos: stand)
        talk.isOverviewPresented = true
        XCTAssertNil(command("1", .command, in: talk))
    }

    func test_aDemo_stopsTheTalkStepping() {
        XCTAssertNil(command(.rightArrow, in: demoing))
        XCTAssertNil(command(.leftArrow, in: demoing))
        XCTAssertNil(command("g", in: demoing))
    }

    func test_aNumber_isNotACommand_withoutCommand() {
        XCTAssertNil(command("1", in: connected))
        XCTAssertNil(command("1", in: demoing))
        XCTAssertNil(command("1", [.command, .shift], in: connected))
    }

    func test_escape_doesNothing_whileADemoIsShown() {
        XCTAssertNil(command(.escape, in: demoing))
    }

    func test_otherKeys_areLeftAlone() {
        XCTAssertNil(command("a", in: presenting))
        XCTAssertNil(command("s", in: connected))
        XCTAssertNil(command(.space, in: presenting))
    }
}
