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

    /// The simulator to show in a talk, connected while the deck is
    /// previewed and kept across talks.
    let simulator = SimulatorLink()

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
        talk = Talk(simulator: simulator)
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

    /// The simulator the talk can show over its slides, for a demo, if it can
    /// show one: the session's.
    let simulator: SimulatorLink?

    /// Whether the simulator is shown over the slides.
    var isSimulatorPresented = false

    /// When the talk started, which its clock counts from.
    let startedAt: Date

    init(startedAt: Date = .now, simulator: SimulatorLink? = nil) {
        self.startedAt = startedAt
        self.simulator = simulator
    }

    /// Whether there is a simulator to show: one connected.
    var hasSimulator: Bool {
        simulator?.device != nil
    }

    /// Whether something lies over the slides, the overview or the
    /// simulator, which the arrows and clicks then leave alone: neither must
    /// quietly step the talk.
    var coversSlides: Bool {
        isOverviewPresented || isSimulatorPresented
    }
}
