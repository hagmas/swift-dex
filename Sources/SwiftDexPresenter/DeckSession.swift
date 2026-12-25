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

    /// The demos to show in a talk, those bound to a key connected while the
    /// deck is previewed and kept across talks.
    let demos: DemoStand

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

    init(deck: D, sources: [any DemoSource] = []) {
        controller = DeckController(deck: deck)
        demos = DemoStand(sources: sources, defaults: .standard)
    }

    /// Starts the talk at the beginning of the slide the preview is on.
    func play() {
        controller.randomAccess(slideNumber: controller.slideNumber)
        talk = Talk(demos: demos)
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

    /// The demos the talk can show, if it can show any: the session's.
    let demos: DemoStand?

    /// The demo shown last, which is still drawn as it goes away.
    private(set) var demo: BoundDemo?

    /// Whether a demo is shown, over the slides or beside them.
    private(set) var isDemoPresented = false

    /// When the talk started, which its clock counts from.
    let startedAt: Date

    init(startedAt: Date = .now, demos: DemoStand? = nil) {
        self.startedAt = startedAt
        self.demos = demos
    }

    /// The demo shown, if one is.
    var presented: BoundDemo? {
        isDemoPresented ? demo : nil
    }

    /// Whether the given demo is the one shown.
    func isPresenting(_ demo: BoundDemo) -> Bool {
        presented === demo
    }

    /// Whether a demo's key does anything: there is something to show or,
    /// even if the demo has gone, it is shown and can be put away.
    func canToggle(_ demo: BoundDemo) -> Bool {
        demo.isThere || isPresenting(demo)
    }

    /// Shows a demo, in place of any other.
    func present(_ demo: BoundDemo) {
        self.demo = demo
        isDemoPresented = true
    }

    /// Puts away the demo shown.
    func dismissDemo() {
        isDemoPresented = false
    }

    /// Whether something lies over the slides, the overview or a
    /// demo, which the arrows and clicks then leave alone: neither must
    /// quietly step the talk.
    var coversSlides: Bool {
        isOverviewPresented || isDemoPresented
    }
}
