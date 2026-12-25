import SwiftUI

/// What is behind a slide: the deck's `background(at:)`, over the deck style's
/// `backgroundColor`, which shows where the background is see-through.
struct DeckBackground<D: Deck>: View {
    let controller: DeckController<D>
    let slideNumber: Int

    var body: some View {
        let size = D.deckStyle.slideSize
        ZStack {
            D.deckStyle.colorStyle.backgroundColor
            controller.deck.background(
                at: DeckPosition(slideNumber: slideNumber, slideCount: controller.slideCount)
            )
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}
