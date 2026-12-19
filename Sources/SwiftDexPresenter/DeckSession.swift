import SwiftDex
import SwiftUI

/// A deck open in `DeckScenes`: previewed, or being played as a talk.
@Observable
@MainActor
final class DeckSession<D: Deck> {
    /// Where in the deck it is, previewed or played: one controller for both,
    /// so a talk starts where the preview is and the preview is left where it
    /// ended.
    let controller: DeckController<D>

    /// The talk being played, if one is.
    ///
    /// It holds what only a talk has, such as its overview. It is made afresh
    /// when a talk starts and goes when it ends, so nothing of one talk is
    /// left over for the preview or the next.
    private(set) var talk: Talk?

    /// Whether the deck is being played as a talk, rather than previewed.
    var isPlaying: Bool {
        talk != nil
    }

    init(deck: D) {
        controller = DeckController(deck: deck)
    }

    /// Starts the talk at the beginning of the slide the preview is on.
    func play() {
        controller.randomAccess(slideNumber: controller.slideNumber)
        talk = Talk()
    }

    /// Ends the talk, leaving the preview on the slide it ended on.
    func end() {
        talk = nil
    }
}

/// What a talk has that a preview does not, shared by every window the talk
/// is shown in.
///
/// The windows read it whole and change it only through `DeckCommand`, so
/// what may happen when — such as no click stepping the slides while the
/// overview covers them — is decided in one place.
@Observable
@MainActor
final class Talk {
    /// Whether the grid overview is open.
    ///
    /// It is shown to the audience on purpose, to jump to a slide during
    /// questions say, so every window of the talk shows it together.
    var isOverviewPresented = false

    /// When the talk started, which its clock counts from.
    let startedAt: Date

    init(startedAt: Date = .now) {
        self.startedAt = startedAt
    }

    /// Whether something lies over the slides, which the arrows and clicks
    /// then leave alone: browsing the overview must not quietly step the
    /// talk.
    var coversSlides: Bool {
        isOverviewPresented
    }
}
