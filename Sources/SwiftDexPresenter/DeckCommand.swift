import SwiftDex
import SwiftUI

/// What a key or a button asks of a talk: every change a talk's windows make
/// to it goes through one.
///
/// Keys are read outside `DeckView`, by `DeckKeys`, which passes none on while
/// a view that is typed in — a text field, a web page in a demo — holds the
/// focus: the keys are its own.
enum DeckCommand: Equatable {
    case forward
    case backward
    case toggleOverview
    case closeOverview

    /// Shows the demo bound to the key, in place of any other, or puts it away
    /// if it is the one shown.
    case toggleDemo(Int)

    /// The command a key press asks for, if any.
    ///
    /// What has to do with a demo is asked for with ⌘ and a number, and
    /// everything else of a talk without. Keys held down with ⌥, ⌃ or ⇧, or
    /// with ⌘ otherwise, are never commands: they are left for the menus and
    /// for whatever else the window holds.
    ///
    /// - Parameters:
    ///   - key: The key pressed.
    ///   - modifiers: The modifier keys held with it.
    ///   - isRepeat: Whether the press is the key repeating while held.
    ///   - talk: The talk, if the deck is being played as one. Without it, as
    ///     in a preview, there is no overview for G to open.
    /// - Returns: The command, or `nil` if the key is not one.
    @MainActor
    static func command(
        for key: KeyEquivalent,
        modifiers: EventModifiers,
        isRepeat: Bool,
        talk: Talk?
    ) -> DeckCommand? {
        guard modifiers.isDisjoint(with: [.option, .control, .shift]) else {
            return nil
        }
        if modifiers.contains(.command) {
            return isRepeat ? nil : demoCommand(for: key, talk: talk)
        }
        switch key {
        case .rightArrow:
            // The live slide lies underneath the grid while it is open, and
            // browsing the grid must not quietly advance the talk.
            return talk?.coversSlides == true ? nil : .forward
        case .leftArrow:
            return talk?.coversSlides == true ? nil : .backward
        case "g":
            return isRepeat || talk == nil || talk?.isDemoPresented == true ? nil : .toggleOverview
        case .escape:
            // Left alone otherwise, for a view inside that has something of
            // its own to undo, such as a camera the presenter has moved.
            guard let talk, !isRepeat, !talk.isDemoPresented else {
                return nil
            }
            return talk.isOverviewPresented ? .closeOverview : nil
        default:
            return nil
        }
    }

    /// The command a key held with ⌘ asks for, if any.
    @MainActor
    private static func demoCommand(for key: KeyEquivalent, talk: Talk?) -> DeckCommand? {
        guard
            let number = key.character.wholeNumberValue,
            let talk, !talk.isOverviewPresented,
            let demo = talk.demos?.demo(boundTo: number),
            talk.canToggle(demo)
        else {
            return nil
        }
        return .toggleDemo(number)
    }

    /// Does the command.
    ///
    /// - Parameters:
    ///   - controller: Where in the deck the talk is.
    ///   - talk: The talk, if the deck is being played as one. Without it,
    ///     only stepping does anything.
    @MainActor
    func perform<D: Deck>(on controller: DeckController<D>, in talk: Talk?) {
        switch self {
        case .forward:
            controller.forward()
        case .backward:
            controller.backward()
        case .toggleOverview:
            talk?.isOverviewPresented.toggle()
        case .closeOverview:
            talk?.isOverviewPresented = false
        case .toggleDemo(let key):
            guard let talk, let demo = talk.demos?.demo(boundTo: key) else {
                return
            }
            if talk.isPresenting(demo) {
                talk.dismissDemo()
            }
            else {
                talk.present(demo)
            }
        }
    }
}
