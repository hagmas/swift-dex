import SwiftUI

/// The demos a talk can show, and the one chosen, which is connected.
///
/// It is chosen while the deck is previewed, so the talk has it from its
/// first slide, and it stays connected, across talks, until it is let go of or
/// is there no more.
@Observable
@MainActor
final class DemoStand {
    /// Where its demos are found.
    let sources: [any DemoSource]

    /// The demo to show in a talk, if one is chosen: connected, or being
    /// connected to.
    private(set) var chosen: (any Demo)?

    /// The demo drawn where a talk shows one: the one chosen or, once that is
    /// let go of, still that one, which says itself that it is gone.
    private(set) var shown: (any Demo)?

    /// Why the demo last chosen could not be connected to, if it could not.
    private(set) var problem: String?

    init(sources: [any DemoSource]) {
        self.sources = sources
    }

    /// Connects to a demo, letting go of any other.
    func choose(_ demo: any Demo) async {
        letGo()
        chosen = demo
        shown = demo
        do {
            try await demo.connect()
        }
        catch {
            // Another may have been chosen meanwhile.
            if chosen === demo {
                letGo()
                problem = error.localizedDescription
            }
        }
    }

    /// Lets go of the demo chosen.
    func letGo() {
        chosen?.disconnect()
        chosen = nil
        problem = nil
    }

    /// Looks again at which demos there are, and lets go of the one chosen if
    /// it is there no more.
    func refresh() async {
        for source in sources {
            await source.refresh()
        }
        if let chosen, !sources.contains(where: { $0.demos.contains { $0 === chosen } }) {
            letGo()
        }
    }

    /// Looks at which demos there are every few seconds, for as long as the
    /// task that calls it runs.
    func watch() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(3))
        }
    }
}
