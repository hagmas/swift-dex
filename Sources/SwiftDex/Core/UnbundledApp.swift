import AppKit

package extension NSApplication {
    /// Makes an app that is run without a bundle an app like any other.
    ///
    /// `swift run` runs a bare executable, which macOS takes for a tool that
    /// works in the background: its windows open, but it has no Dock icon or
    /// menu bar, and no key reaches it. An app in a bundle is left as it is.
    static func becomeRegularIfUnbundled() {
        guard Bundle.main.bundleIdentifier == nil else {
            return
        }
        // Once the app has launched, which it may not have yet.
        DispatchQueue.main.async {
            guard shared.activationPolicy() != .regular else {
                return
            }
            shared.setActivationPolicy(.regular)
            shared.activate()
        }
    }
}
