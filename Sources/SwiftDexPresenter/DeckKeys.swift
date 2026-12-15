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
    ///   - isOverviewPresented: Whether the talk's overview is open, which G
    ///     opens and closes. Without it, as in a preview, G does nothing.
    ///   - onExit: What Escape does last of all, if anything: once a moved
    ///     camera has put itself back and the overview is shut. It comes as
    ///     the window's cancel command, which reaches this view only when
    ///     the focused view inside has not used Escape itself.
    /// - Returns: The view, stepping the talk with the keys.
    func deckKeys<D: Deck>(
        _ controller: DeckController<D>,
        isOverviewPresented: Binding<Bool>? = nil,
        onExit: (() -> Void)? = nil
    ) -> some View {
        modifier(DeckKeys(controller: controller, isOverviewPresented: isOverviewPresented, onExit: onExit))
    }
}

private struct DeckKeys<D: Deck>: ViewModifier {
    let controller: DeckController<D>
    let isOverviewPresented: Binding<Bool>?
    let onExit: (() -> Void)?

    /// Whether the view holds the focus itself.
    ///
    /// Keys reach it while it, or a view inside it, holds the focus. It takes
    /// the focus when it appears, and a view inside may take it from there —
    /// a camera the presenter moves does. It takes it back when the slide
    /// changes and the focus is left nowhere: the view inside that held it is
    /// gone, and with the focus nowhere no key would reach the talk at all.
    /// Focus elsewhere in the window, such as on a list of slides beside the
    /// talk, stays where it is.
    ///
    /// Not `defaultFocus`: while it is set, no view inside can take the focus.
    @FocusState private var isFocused: Bool

    /// The window the view is in, to see where its focus is.
    @State private var window = WeakWindow()

    func body(content: Content) -> some View {
        content
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .onAppear {
                isFocused = true
            }
            // A view put in place of another, as a talk takes the preview's
            // place, may ask for the focus before it is in its window, and
            // the window then holds no focus at all. Taken whenever the window
            // becomes key with the focus nowhere, it is there by the first key.
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
                guard let key = $0.object as? NSWindow, key === window.window, isFocusNowhere else {
                    return
                }
                isFocused = true
            }
            .onChange(of: controller.slideNumber) {
                // Once the old slide's views have gone, with any focus they
                // held.
                DispatchQueue.main.async {
                    if isFocusNowhere {
                        isFocused = true
                    }
                }
            }
            .onWindow { window.window = $0 }
            .onKeyPress(phases: [.down, .repeat]) { press in
                guard
                    let command = DeckCommand.command(
                        for: press.key,
                        modifiers: press.modifiers,
                        isRepeat: press.phase == .repeat,
                        in: DeckCommand.Context(
                            isOverviewPresented: isOverviewPresented?.wrappedValue ?? false,
                            hasOverview: isOverviewPresented != nil,
                            isTyping: isTyping
                        )
                    )
                else {
                    return .ignored
                }
                command.perform(on: controller, isOverviewPresented: isOverviewPresented)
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

    /// Whether the view's window has no view in it holding the focus.
    private var isFocusNowhere: Bool {
        guard let window = window.window else {
            return false
        }
        let responder = window.firstResponder
        return responder == nil || responder === window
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
