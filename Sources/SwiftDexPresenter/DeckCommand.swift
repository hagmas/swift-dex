import SwiftDex
import SwiftUI

/// What a key asks of a talk: one of the moves a `DeckController` makes.
///
/// Keys are read here, outside `DeckView`, so that a view in the deck that
/// wants the keys — a text field, a web page in a demo — has them first. Only
/// a key it leaves unhandled reaches the presenter and becomes a command.
enum DeckCommand: Equatable {
    case forward
    case backward
    case toggleOverview
    case closeOverview
    case returnCameraToScript

    /// What the talk is doing when a key arrives, which decides what the key
    /// means.
    struct Context: Equatable {
        var isOverviewPresented: Bool
        var isCameraOffScript: Bool
    }

    /// The command a key press asks for, if any.
    ///
    /// Keys held down with ⌘, ⌥, ⌃ or ⇧ are never commands: they are left for
    /// the menus and for whatever else the window holds.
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
            return isRepeat ? nil : .toggleOverview
        case .escape:
            if isRepeat {
                return nil
            }
            if context.isOverviewPresented {
                return .closeOverview
            }
            return context.isCameraOffScript ? .returnCameraToScript : nil
        default:
            return nil
        }
    }

    /// Makes the move on the controller.
    @MainActor
    func perform<D: Deck>(on controller: DeckController<D>) {
        switch self {
        case .forward:
            controller.forward()
        case .backward:
            controller.backward()
        case .toggleOverview, .closeOverview:
            controller.toggleOverview()
        case .returnCameraToScript:
            controller.returnCameraToScript()
        }
    }
}

extension DeckController {
    var commandContext: DeckCommand.Context {
        DeckCommand.Context(
            isOverviewPresented: isOverviewPresented,
            isCameraOffScript: isCameraOffScript
        )
    }
}
