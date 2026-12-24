import SwiftUI

/// Something that can be shown in a talk beside its slides, or over them, for
/// a demo: a simulator, say.
///
/// It is given a space, which stays as it is for as long as it is shown, and
/// what it does there is its own. It knows nothing of the slides, nor of how
/// it is shown.
///
/// The presenter finds demos in a `DemoSource`, which is given to
/// `DeckScenes`.
@MainActor
public protocol Demo: AnyObject, Observable {
    associatedtype Body: View
    associatedtype Controls: View

    /// What it is told from others by, the same from one launch to the next.
    var id: String { get }

    /// What the presenter knows it by, such as a device's name.
    var name: String { get }

    /// What else tells it from others of the same name, if anything, such as
    /// the system a device runs.
    var detail: String? { get }

    /// The symbol that stands for it on a button.
    var systemImage: String { get }

    /// Makes it ready to be shown, before the talk.
    ///
    /// It may be let go of before it is ready, and then stays so.
    func connect() async throws

    /// Lets go of what `connect()` took hold of.
    func disconnect()

    /// The demo, drawn in the space it is given, whatever its size.
    @ViewBuilder var body: Body { get }

    /// The demo's buttons, if it has any, together in one bar.
    ///
    /// Where they stand, and how they come in, is not the demo's: the talk
    /// puts them at its bottom right.
    @ViewBuilder var controls: Controls { get }
}

/// Where demos of one kind are found, such as the simulators running on this
/// Mac.
@MainActor
public protocol DemoSource: AnyObject, Observable {
    /// What its demos are, as the menu they are added from says it, such as
    /// "Simulator".
    ///
    /// It tells the source from others, and is kept with the keys its demos
    /// are bound to, so it stays the same from one launch to the next.
    var name: String { get }

    /// The symbol that stands for its demos in that menu.
    var systemImage: String { get }

    /// The demos there are, as last looked at: the same objects from one look
    /// to the next, for as long as they are there.
    ///
    /// A demo that is no longer among them is let go of.
    var demos: [any Demo] { get }

    /// Why there are no demos, while there are none.
    var problem: String? { get }

    /// Looks again at which demos there are.
    ///
    /// It is asked to every few seconds, while the deck is previewed and while
    /// a talk plays.
    func refresh() async
}
