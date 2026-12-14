import SwiftDex
import SwiftUI

/// The presenter's window: the talk as the audience sees it, and buttons to
/// step it.
///
/// The slide is a `PresentationView` of its own on the same controller, so it
/// is clicked and keyed through as the audience's is.
public struct PresenterView<D: Deck>: View {
    let controller: DeckController<D>

    /// Shows the talk the given controller drives.
    ///
    /// - Parameter controller: The presentation state to observe and drive.
    public init(controller: DeckController<D>) {
        self.controller = controller
    }

    /// The slide, with the controls under it.
    public var body: some View {
        VStack(spacing: 12) {
            PresentationView(controller: controller)
                .aspectRatio(D.deckStyle.slideSize, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(radius: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            controls
        }
        .padding(20)
        .background(.background.secondary)
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Button {
                controller.backward()
            } label: {
                Image(systemName: "chevron.left")
            }
            .help("A click back")
            Text(
                "Slide \(controller.slideNumber + 1) of \(controller.slideCount), "
                    + "click \(controller.currentClick) of \(controller.totalClicks)"
            )
            .monospacedDigit()
            .frame(minWidth: 220)
            Button {
                controller.forward()
            } label: {
                Image(systemName: "chevron.right")
            }
            .help("A click on")
        }
    }
}
