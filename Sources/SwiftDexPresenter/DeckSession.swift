import SwiftDex
import SwiftUI

/// A deck open in `DeckScenes`: previewed, or being played as a talk.
@Observable
@MainActor
final class DeckSession<D: Deck> {
    /// The talk, previewed or played: one controller for both, so a talk
    /// starts where the preview is and the preview is left where it ended.
    let controller: DeckController<D>

    /// Whether the deck is being played as a talk, rather than previewed.
    private(set) var isPlaying = false

    init(deck: D) {
        controller = DeckController(deck: deck)
    }

    /// Starts the talk at the beginning of the slide the preview is on.
    func play() {
        if controller.isOverviewPresented {
            controller.toggleOverview()
        }
        controller.randomAccess(slideNumber: controller.slideNumber)
        isPlaying = true
    }

    /// Ends the talk, leaving the preview on the slide it ended on.
    func end() {
        if controller.isOverviewPresented {
            controller.toggleOverview()
        }
        isPlaying = false
    }
}
