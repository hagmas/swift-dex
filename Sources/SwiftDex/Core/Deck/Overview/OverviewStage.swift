import SwiftUI

/// Hosts a deck surface's two performance states — the live presentation and
/// the grid overview — and the travel between them.
///
/// The whole transition is one number. `progress` is 0 while presenting and 1
/// once the overview has settled, and every frame in between is arithmetic on
/// it: the live slide's rectangle is interpolated from the full surface to its
/// cell, and the grid exists only while the number is above zero. Nothing is
/// measured, nothing is cross-faded, and a closed overview costs one comparison.
struct OverviewStage<D: Deck, Presentation: View>: View {
    @Environment(\.slideSize) private var slideSize
    @Environment(\.colorStyle) private var colorStyle

    let controller: DeckController<D>

    /// Whether the overview is open: the host's to say.
    @Binding var isPresented: Bool
    @ViewBuilder let presentation: () -> Presentation

    /// Whether the overview is open as drawn, following `isPresented` with an
    /// animation of its own.
    ///
    /// The host only flips a value; how the overview opens is this view's
    /// business. Following it here, rather than animating whatever changes
    /// with it, keeps a jump to another slide out of the animation: picking a
    /// cell changes the slide and shuts the overview at once, and the slide
    /// must not push in while the grid closes.
    @State private var isShown = false

    /// How far the grid is scrolled, in slide units.
    ///
    /// Written by the grid while the presenter scrolls, and written here when
    /// the overview opens — where the position is not read but decided.
    @State private var scrollY: CGFloat = 0
    @State private var scrollAnchor: OverviewScrollAnchor?

    var body: some View {
        OverviewTransitionLayer(
            progress: isShown ? 1 : 0,
            geometry: geometry,
            slideNumber: controller.slideNumber,
            scrollY: scrollY,
            backgroundColor: colorStyle.backgroundColor,
            thumbnail: controller.thumbnails[controller.slideNumber],
            grid: grid,
            presentation: presentation()
        )
        .onAppear {
            isShown = isPresented
        }
        .onChange(of: isPresented) { _, isPresented in
            withAnimation(.spring(duration: 0.4)) {
                isShown = isPresented
            }
        }
    }
}

private extension OverviewStage {
    var geometry: OverviewGeometry {
        OverviewGeometry(slideSize: slideSize, slideCount: controller.slideCount)
    }

    var grid: some View {
        OverviewGridView(
            controller: controller,
            geometry: geometry,
            scrollY: $scrollY,
            scrollAnchor: $scrollAnchor,
            onSelect: select
        )
    }

    /// Jumps to a slide the presenter picked out of the grid.
    ///
    /// The overview shuts. Picking the slide it is on only shuts it, leaving
    /// the slide where it was.
    ///
    /// The scroll anchor moves with it, so the cell they tapped is still under
    /// their cursor if they open the overview again: coming straight back is
    /// the one case where the grid must not re-aim.
    func select(slideNumber: Int) {
        scrollAnchor = OverviewScrollAnchor(slideNumber: slideNumber, offset: scrollY)
        if slideNumber != controller.slideNumber {
            controller.randomAccess(slideNumber: slideNumber)
        }
        isPresented = false
    }
}
