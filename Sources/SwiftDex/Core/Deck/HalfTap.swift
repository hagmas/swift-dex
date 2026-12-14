import SwiftUI

extension View {
    /// Calls `onLeft` for a tap on the view's left half and `onRight` for a
    /// tap on its right half: a click back and a click on, wherever a deck is
    /// stepped through by hand.
    ///
    /// SwiftDex itself steps nothing with it. It is shared, at package level,
    /// by the views that do — SwiftDexPresenter's `PresentationView`, the
    /// exporter's preview, and `SlidePreview` — which say what a tap does.
    ///
    /// The gesture is the view's own rather than laid over it, so a button
    /// inside, or a cell of the overview, is still the one tapped.
    ///
    /// - Parameters:
    ///   - isEnabled: Whether a tap does anything.
    ///   - onLeft: What a tap on the left half does.
    ///   - onRight: What a tap on the right half does.
    /// - Returns: The view, answering taps.
    package func halfTap(
        isEnabled: Bool = true,
        onLeft: @escaping () -> Void,
        onRight: @escaping () -> Void
    ) -> some View {
        modifier(HalfTap(isEnabled: isEnabled, onLeft: onLeft, onRight: onRight))
    }
}

private struct HalfTap: ViewModifier {
    let isEnabled: Bool
    let onLeft: () -> Void
    let onRight: () -> Void

    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                self.width = width
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { tap in
                        if tap.location.x > width / 2 {
                            onRight()
                        }
                        else {
                            onLeft()
                        }
                    },
                isEnabled: isEnabled
            )
    }
}
