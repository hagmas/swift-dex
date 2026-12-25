import SwiftUI

private struct StaticRenderingKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// Whether the view is drawn once, off screen, as for a thumbnail or a page
    /// of a PDF, rather than shown.
    ///
    /// Views that move by themselves, or are drawn by AppKit, which cannot be
    /// drawn off screen, should show a picture in their place then.
    internal(set) var isStaticRendering: Bool {
        get { self[StaticRenderingKey.self] }
        set { self[StaticRenderingKey.self] = newValue }
    }
}
