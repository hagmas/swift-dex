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

    /// The command a key press asks for, if any.
    ///
    /// Keys held down with ⌘, ⌥, ⌃ or ⇧ are never commands: they are left for the menus and for
    /// whatever else the window holds.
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
        guard modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else {
            return nil
        }
        switch key {
        case .rightArrow:
            // The live slide lies underneath the grid while it is open, and
            // browsing the grid must not quietly advance the talk.
            return talk?.coversSlides == true ? nil : .forward
        case .leftArrow:
            return talk?.coversSlides == true ? nil : .backward
        case "g":
            return isRepeat || talk == nil ? nil : .toggleOverview
        case .escape:
            // Left alone otherwise, for a view inside that has something of
            // its own to undo, such as a camera the presenter has moved.
            return talk?.isOverviewPresented == true && !isRepeat ? .closeOverview : nil
        default:
            return nil
        }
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
        }
    }
}
