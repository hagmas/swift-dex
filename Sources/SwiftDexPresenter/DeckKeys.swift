import AppKit
import SwiftDex
import SwiftUI

extension View {
    /// Steps the talk with the keys: the arrows, G for the overview, the
    /// numbers for the demos bound to them, with ⌘ or without, and Escape to
    /// close either.
    ///
    /// The keys are read with `onKeyPress`, and none is taken while a view
    /// that is typed in holds the focus: a text field, or a web page in a
    /// slide. `onKeyPress` on an outer view hears a key before the focused view
    /// inside does — as a shortcut (`keyboardShortcut`, or a menu's key
    /// equivalent) would — so the presenter has to stand aside itself. A
    /// SwiftUI view inside that holds the focus, such as a moved camera, hears
    /// only the keys passed on here: Escape, while the overview is shut and no
    /// demo is shown.
    ///
    /// - Parameters:
    ///   - controller: Where in the deck the keys step.
    ///   - talk: The talk, whose overview G opens and closes. Without it, as
    ///     in a preview, G does nothing.
    ///   - onExit: What Escape does last of all, if anything: once a moved
    ///     camera has put itself back and the overview is shut, and never while
    ///     a demo is shown. It comes as
    ///     the window's cancel command, which reaches this view only when
    ///     the focused view inside has not used Escape itself.
    /// - Returns: The view, stepping the talk with the keys.
    func deckKeys<D: Deck>(
        _ controller: DeckController<D>,
        talk: Talk? = nil,
        onExit: (() -> Void)? = nil
    ) -> some View {
        modifier(DeckKeys(controller: controller, talk: talk, onExit: onExit))
    }
}

private struct DeckKeys<D: Deck>: ViewModifier {
    let controller: DeckController<D>
    let talk: Talk?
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
            // A demo that held the focus, as a web page clicked in does, takes
            // it along when it goes, whether it is put away or another is
            // shown in its place.
            .onChange(of: talk?.presented?.id) { old, _ in
                if old != nil {
                    isFocused = true
                }
            }
            .background { demoShortcuts }
            .onWindow { window.window = $0 }
            .onKeyPress(phases: [.down, .repeat]) { press in
                // The keys are the typed-in view's own, Escape included.
                guard !isTyping else {
                    return .ignored
                }
                // Nothing under a demo hears Escape: not a moved camera, and
                // not the talk, which would end in front of the audience.
                if press.key == .escape, talk?.isDemoPresented == true, !press.modifiers.contains(.command) {
                    return .handled
                }
                guard
                    let command = DeckCommand.command(
                        for: press.key,
                        modifiers: press.modifiers,
                        isRepeat: press.phase == .repeat,
                        talk: talk
                    )
                else {
                    return .ignored
                }
                command.perform(on: controller, in: talk)
                return .handled
            }
            // Unlike onKeyPress, the cancel command goes to the focused view
            // first and comes out here only if it passes it on, so a moved
            // camera answers Escape before the talk ends.
            .onExitCommand {
                guard !isTyping, talk?.isDemoPresented != true else {
                    return
                }
                onExit?()
            }
    }

    /// The keys of the demos: ⌘ with a number.
    ///
    /// Shortcuts, as a web page that has been clicked in takes every key
    /// pressed, and `onKeyPress` never hears of one held with ⌘ then. A
    /// shortcut is asked before the page.
    private var demoShortcuts: some View {
        ForEach(talk?.demos?.bound ?? []) { demo in
            Button(demo.name) {
                // A shortcut held down is pressed again and again.
                let event = NSApp.currentEvent
                let isRepeat = event?.type == .keyDown && event?.isARepeat == true
                DeckCommand.command(for: demo.keyEquivalent, modifiers: .command, isRepeat: isRepeat, talk: talk)?
                    .perform(on: controller, in: talk)
            }
            .keyboardShortcut(demo.keyEquivalent, modifiers: .command)
        }
        .opacity(0)
        .accessibilityHidden(true)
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
