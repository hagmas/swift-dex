import AppKit
import SwiftUI

extension View {
    /// Hides the window's title bar until the pointer comes up to it, as a
    /// window in full screen does.
    ///
    /// The view fills the window, the title bar's place included. With the
    /// pointer elsewhere the window shows nothing but the view: no title, no
    /// buttons. With the pointer at the top, the title bar is drawn over the
    /// view. When the view goes, the window has its title bar back.
    ///
    /// - Returns: The view, filling a window whose title bar shows on hover.
    func hoverTitleBar() -> some View {
        modifier(HoverTitleBar())
    }
}

private struct HoverTitleBar: ViewModifier {
    /// How far down from the window's top the pointer brings the title bar.
    private static let reach: CGFloat = 44

    @State private var window = WeakWindow()
    @State private var isShown = false

    /// The window's title bar as it was, to give back when the view goes.
    @State private var saved: Saved?

    private struct Saved {
        var styleMask: NSWindow.StyleMask
        var titlebarAppearsTransparent: Bool
        var titleVisibility: NSWindow.TitleVisibility
    }

    func body(content: Content) -> some View {
        content
            .ignoresSafeArea()
            .onWindow { newWindow in
                if newWindow == nil {
                    restore()
                }
                window.window = newWindow
                hide(newWindow)
            }
            .onContinuousHover(coordinateSpace: .global) { phase in
                switch phase {
                case .active(let location):
                    show(location.y < Self.reach)
                case .ended:
                    // Still in the window, the pointer is on the title bar's
                    // own buttons, which are over the view.
                    show(window.window?.frame.contains(NSEvent.mouseLocation) ?? false)
                }
            }
            .onDisappear {
                restore()
            }
    }

    private func hide(_ window: NSWindow?) {
        guard let window else {
            return
        }
        saved = Saved(
            styleMask: window.styleMask,
            titlebarAppearsTransparent: window.titlebarAppearsTransparent,
            titleVisibility: window.titleVisibility
        )
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        isShown = true
        show(false)
    }

    private func show(_ shown: Bool) {
        guard let window = window.window, shown != isShown else {
            return
        }
        isShown = shown
        window.titleVisibility = shown ? .visible : .hidden
        window.titlebarAppearsTransparent = !shown
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(kind)?.isHidden = !shown
        }
    }

    private func restore() {
        guard let window = window.window, let saved else {
            return
        }
        show(true)
        window.styleMask = saved.styleMask
        window.titlebarAppearsTransparent = saved.titlebarAppearsTransparent
        window.titleVisibility = saved.titleVisibility
        self.saved = nil
    }
}
