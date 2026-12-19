import SwiftUI

public extension ViewBuilder {
    /// Passes anything else through as it is.
    ///
    /// Once a builder has a `buildExpression` of its own, every expression in
    /// it goes through one. From Xcode 27's SDK, SwiftUI declares none for a
    /// view, and builds toolbars and other content with `ViewBuilder` too
    /// (`ContentBuilder` is its other name), so without this a view or a
    /// toolbar item in a builder matches only the string overloads below.
    static func buildExpression<Content>(_ content: Content) -> Content {
        content
    }

    static func buildExpression(_ content: String) -> some View {
        if let attributedString = try? AttributedString(markdown: content) {
            return Text(attributedString)
        }
        else {
            return Text(content)
        }
    }

    static func buildExpression(_ content: AttributedString) -> some View {
        Text(content)
    }
}
