import AppKit
import SwiftDex
import SwiftUI

extension View {
    /// Steps the talk with the keys: the arrows, G for the overview, and
    /// Escape to close it.
    ///
    /// The keys are read with `onKeyPress`, and none is taken while a view
    /// that is typed in holds the focus: a text field, or a web page in a
    /// slide. `onKeyPress` on an outer view hears a key before the focused view
    /// inside does — as a shortcut (`keyboardShortcut`, or a menu's key
    /// equivalent) would — so the presenter has to stand aside itself. A
    /// SwiftUI view inside that holds the focus, such as a moved camera, hears
    /// only the keys passed on here: Escape, while the overview is shut.
    ///
    /// - Parameters:
    ///   - controller: The talk the keys step.
    ///   - onExit: What Escape does last of all, if anything: once a moved
    ///     camera has put itself back and the overview is shut. It comes as
    ///     the window's cancel command, which reaches this view only when
    ///     the focused view inside has not used Escape itself.
    /// - Returns: The view, stepping the talk with the keys.
    func deckKeys<D: Deck>(
        _ controller: DeckController<D>,
        onExit: (() -> Void)? = nil
    ) -> some View {
        modifier(DeckKeys(controller: controller, onExit: onExit))
    }
}

private struct DeckKeys<D: Deck>: ViewModifier {
    let controller: DeckController<D>
    let onExit: (() -> Void)?

    /// Whether the view holds the focus itself.
    ///
    /// Keys reach it while it, or a view inside it, holds the focus. It takes
    /// the focus when it appears, and a view inside may take it from there —
    /// a camera the presenter moves does. It takes it back when the slide
    /// changes: the view that held it may be gone, and with the focus nowhere
    /// no key would reach the talk at all.
    ///
    /// Not `defaultFocus`: while it is set, no view inside can take the focus.
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .onAppear {
                isFocused = true
            }
            .onChange(of: controller.slideNumber) {
                isFocused = true
            }
            .onKeyPress(phases: [.down, .repeat]) { press in
                guard
                    let command = DeckCommand.command(
                        for: press.key,
                        modifiers: press.modifiers,
                        isRepeat: press.phase == .repeat,
                        in: DeckCommand.Context(
                            isOverviewPresented: controller.isOverviewPresented,
                            isTyping: isTyping
                        )
                    )
                else {
                    return .ignored
                }
                command.perform(on: controller)
                return .handled
            }
            // Unlike onKeyPress, the cancel command goes to the focused view
            // first and comes out here only if it passes it on, so a moved
            // camera answers Escape before the talk ends.
            .onExitCommand {
                guard !isTyping else {
                    return
                }
                onExit?()
            }
    }

    /// Whether the focus is in a view that is typed in.
    ///
    /// Read from AppKit: a SwiftUI `TextField` and a web page both hold the
    /// focus as an AppKit view that takes text input, while a SwiftUI view
    /// that is merely focusable does not.
    private var isTyping: Bool {
        NSApp.keyWindow?.firstResponder is NSTextInputClient
    }
}
