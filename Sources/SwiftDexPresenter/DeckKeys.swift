import SwiftDex
import SwiftUI

extension View {
    /// Steps the talk with the keys: the arrows, G for the overview, and
    /// Escape to close it or to put a moved camera back.
    ///
    /// The keys are read with `onKeyPress`, which hears a key only after the
    /// focused view inside has passed on it. That is the point: a shortcut
    /// (`keyboardShortcut`, or a menu's key equivalent) takes its key before
    /// the focused view sees it, so a text field or a web page in a slide
    /// could never be typed in.
    func deckKeys<D: Deck>(_ controller: DeckController<D>) -> some View {
        modifier(DeckKeys(controller: controller))
    }
}

private struct DeckKeys<D: Deck>: ViewModifier {
    let controller: DeckController<D>

    /// Whether the view holds the focus, which it must for any key to reach it.
    ///
    /// It takes it when it appears; a view inside may take it from there.
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .defaultFocus($isFocused, true)
            .onAppear {
                isFocused = true
            }
            .onKeyPress(phases: [.down, .repeat]) { press in
                guard
                    let command = DeckCommand.command(
                        for: press.key,
                        modifiers: press.modifiers,
                        isRepeat: press.phase == .repeat,
                        in: controller.commandContext
                    )
                else {
                    return .ignored
                }
                command.perform(on: controller)
                return .handled
            }
    }
}
