import AppKit
import SwiftUI

extension View {
    /// Tells `onWindow` which AppKit window the view is in, whenever that
    /// changes.
    ///
    /// - Parameter onWindow: Called with the window the view has moved into,
    ///   or nil when it has left one.
    /// - Returns: The view, telling `onWindow` of its window.
    func onWindow(_ onWindow: @escaping (NSWindow?) -> Void) -> some View {
        background(WindowReader(onWindow: onWindow))
    }
}

/// A window, held without keeping it alive.
@MainActor
final class WeakWindow {
    weak var window: NSWindow?
}

private struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> WindowView {
        WindowView(onWindow: onWindow)
    }

    func updateNSView(_ view: WindowView, context: Context) {
        view.onWindow = onWindow
    }

    final class WindowView: NSView {
        var onWindow: (NSWindow?) -> Void

        init(onWindow: @escaping (NSWindow?) -> Void) {
            self.onWindow = onWindow
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow(window)
        }
    }
}
