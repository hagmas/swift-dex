import SwiftUI

/// The slide a controller is on, standing still at its current click, drawn
/// the size the deck's slides are: for drawing a slide off screen, with
/// `ImageRenderer`, as it rests once a click has played out.
///
/// It takes the controller's state as it is, click counts the presentation
/// registered included, so it matches what the audience sees at that click —
/// item by item through a `Bullets`, which a preview, knowing no click
/// counts, takes in one step. The state is held still: drawing never writes
/// back to the controller. Views that cannot be drawn off screen, such as
/// video, stand in as they do in thumbnails.
///
/// Only for SwiftDexExport, which needs a slide as it stands at a click and
/// has no window to capture for a page of a PDF; nothing in a talk uses it.
package struct SlideSnapshot<D: Deck>: View {
    private let controller: DeckController

    /// The slide `controller` is on, at its current click.
    ///
    /// - Parameters:
    ///   - deck: The deck the controller was created with, for its style.
    ///   - controller: The presentation to take the slide and click from.
    package init(deck: D, controller: DeckController) {
        self.controller = controller
    }

    package var body: some View {
        let size = D.deckStyle.slideSize
        var state = controller.state
        // At rest: nothing has just been clicked.
        state.latestUserOperation = nil
        return controller.flow[controller.slideNumber].0
            .createView(state: .constant(state))
            .frame(width: size.width, height: size.height)
            .background {
                D.deckStyle.colorStyle.backgroundColor
            }
            .clipped()
            .environment(\.fontStyle, D.deckStyle.fontStyle)
            .environment(\.colorStyle, D.deckStyle.colorStyle)
            .environment(\.slideSize, size)
            .environment(\.slideValueStore, controller.slideValueStore)
            .environment(\.isStaticRendering, true)
    }
}
