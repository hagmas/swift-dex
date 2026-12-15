import SwiftDex
import SwiftUI

/// What a key asks of a talk: one of the moves a `DeckController` makes.
///
/// Keys are read here, outside `DeckView`, and none becomes a command while a
/// view that is typed in — a text field, a web page in a demo — holds the
/// focus: the keys are its own.
enum DeckCommand: Equatable {
    case forward
    case backward
    case toggleOverview
    case closeOverview

    /// What the talk is doing when a key arrives, which decides what the key
    /// means.
    struct Context: Equatable {
        var isOverviewPresented: Bool

        /// Whether there is an overview to open: a talk has one, a preview
        /// does not.
        var hasOverview = true

        /// Whether a view that is typed in holds the focus.
        var isTyping = false
    }

    /// The command a key press asks for, if any.
    ///
    /// No key is a command while something is typed in. Keys held down with
    /// ⌘, ⌥, ⌃ or ⇧ are never commands: they are left for the menus and for
    /// whatever else the window holds.
    ///
    /// - Parameters:
    ///   - key: The key pressed.
    ///   - modifiers: The modifier keys held with it.
    ///   - isRepeat: Whether the press is the key repeating while held.
    ///   - context: What the talk is doing.
    /// - Returns: The command, or `nil` if the key is not one.
    static func command(
        for key: KeyEquivalent,
        modifiers: EventModifiers,
        isRepeat: Bool,
        in context: Context
    ) -> DeckCommand? {
        guard !context.isTyping else {
            return nil
        }
        guard modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else {
            return nil
        }
        switch key {
        case .rightArrow:
            // The live slide lies underneath the grid while it is open, and
            // browsing the grid must not quietly advance the talk.
            return context.isOverviewPresented ? nil : .forward
        case .leftArrow:
            return context.isOverviewPresented ? nil : .backward
        case "g":
            return isRepeat || !context.hasOverview ? nil : .toggleOverview
        case .escape:
            // Left alone otherwise, for a view inside that has something of
            // its own to undo, such as a camera the presenter has moved.
            return context.isOverviewPresented && !isRepeat ? .closeOverview : nil
        default:
            return nil
        }
    }

    /// Does the command to the talk.
    ///
    /// - Parameters:
    ///   - controller: Where in the deck the talk is.
    ///   - isOverviewPresented: Whether the talk's overview is open, if it has
    ///     one.
    @MainActor
    func perform<D: Deck>(on controller: DeckController<D>, isOverviewPresented: Binding<Bool>?) {
        switch self {
        case .forward:
            controller.forward()
        case .backward:
            controller.backward()
        case .toggleOverview, .closeOverview:
            isOverviewPresented?.wrappedValue.toggle()
        }
    }
}
