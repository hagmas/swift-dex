import SwiftUI

private struct StaticRenderingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isStaticRendering: Bool {
        get { self[StaticRenderingKey.self] }
        set { self[StaticRenderingKey.self] = newValue }
    }
}

private struct TakesKeysKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Whether a `DeckView` answers keys: the arrows that step through the
    /// talk, and those that open and close the overview.
    ///
    /// They are shortcuts of the window, which come before a text field's
    /// own use of the keys, so a window that has text fields beside a deck
    /// turns them off while one is typed in. Only for SwiftDexExport: a talk
    /// always wants them.
    package var takesKeys: Bool {
        get { self[TakesKeysKey.self] }
        set { self[TakesKeysKey.self] = newValue }
    }
}

private struct IsMirrorKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// Whether this surface mirrors a presentation that is primarily shown
    /// elsewhere (e.g. a presenter display echoing the audience window).
    ///
    /// Views can read this to reduce rendering cost or substitute content
    /// that cannot exist on two surfaces at once. Set it on a secondary
    /// `DeckView`:
    ///
    /// ```swift
    /// DeckView(controller: controller)
    ///     .environment(\.isMirror, true)
    /// ```
    var isMirror: Bool {
        get { self[IsMirrorKey.self] }
        set { self[IsMirrorKey.self] = newValue }
    }
}
