import AppKit
import SwiftUI

extension View {
    /// Hides the window's title bar until the pointer comes up to it, as a
    /// window in full screen does.
    ///
    /// The view fills the window, the title bar's place included. With the
    /// pointer elsewhere the window shows nothing but the view: no title, no
    /// buttons. With the pointer at the top, the title bar fades in over the
    /// view. When the view goes, the window has its title bar back.
    ///
    /// - Returns: The view, filling a window whose title bar shows on hover.
    func hoverTitleBar() -> some View {
        modifier(HoverTitleBar())
    }
}

private struct HoverTitleBar: ViewModifier {
    @State private var titleBar = TitleBar()

    func body(content: Content) -> some View {
        content
            .ignoresSafeArea()
            // Said to SwiftUI, which otherwise draws the title bar's
            // background again when the window becomes key. A web page under a
            // title bar with a background moves its content down, clear of it.
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .onWindow { window in
                titleBar.take(window)
            }
            .onDisappear {
                titleBar.take(nil)
            }
    }
}

/// A window's title bar, hidden until the pointer comes up to it, and given
/// back as it was.
///
/// Where the pointer is, is looked at a few times a second rather than heard
/// from hover: hover reaches a view only while nothing is over it, and the
/// title bar is over the view at the very place the pointer is to bring it.
@MainActor
private final class TitleBar {
    /// How far down from the window's top the pointer brings the title bar.
    private static let reach: CGFloat = 44

    /// How long the title bar takes to fade in or out.
    private static let fade: TimeInterval = 0.15

    /// How often the pointer is looked at.
    private static let interval: TimeInterval = 0.1

    private weak var window: NSWindow?
    private var isShown = true
    private var timer: Timer?

    /// The window's title bar as it was, to give back.
    private var saved: (NSWindow.StyleMask, Bool, NSWindow.TitleVisibility)?

    /// The view the window's title and buttons are drawn in.
    private var bar: NSView? {
        window?.standardWindowButton(.closeButton)?.superview
    }

    /// Gives the title bar back to the window it was taken from, if any, and
    /// takes the given window's, hidden.
    func take(_ newWindow: NSWindow?) {
        guard newWindow !== window else {
            return
        }
        giveBack()
        guard let newWindow else {
            return
        }
        window = newWindow
        saved = (
            newWindow.styleMask, newWindow.titlebarAppearsTransparent,
            newWindow.titleVisibility
        )
        newWindow.styleMask.insert(.fullSizeContentView)
        newWindow.titlebarAppearsTransparent = true
        newWindow.titleVisibility = .visible
        show(false, animated: false)
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.follow()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Shows the title bar while the pointer is in the window, near its top.
    ///
    /// Nothing changes while a mouse button is held. A window dragged by its
    /// title bar reports where it is a little after the pointer has moved, so
    /// the pointer would seem to leave the bar, again and again, all through
    /// the drag; and something dragged up to the top of the slide has no use
    /// for the bar either.
    private func follow() {
        guard let frame = window?.frame, NSEvent.pressedMouseButtons == 0 else {
            return
        }
        let pointer = NSEvent.mouseLocation
        show(frame.contains(pointer) && frame.maxY - pointer.y < Self.reach)
    }

    /// Fades the title bar — its buttons and title together — in or out.
    private func show(_ shown: Bool, animated: Bool = true) {
        guard shown != isShown, let bar else {
            return
        }
        isShown = shown
        if shown {
            bar.isHidden = false
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? Self.fade : 0
            bar.animator().alphaValue = shown ? 1 : 0
        } completionHandler: {
            // Faded out, it is hidden too, or its buttons would still take
            // clicks.
            MainActor.assumeIsolated {
                if !self.isShown {
                    bar.isHidden = true
                }
            }
        }
    }

    private func giveBack() {
        timer?.invalidate()
        timer = nil
        guard let window, let saved else {
            return
        }
        show(true, animated: false)
        window.styleMask = saved.0
        window.titlebarAppearsTransparent = saved.1
        window.titleVisibility = saved.2
        self.window = nil
        self.saved = nil
    }
}
