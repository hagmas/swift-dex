import SwiftDex
import SwiftUI

/// A deck as it is presented: `DeckView`, stepped through with a click or the
/// keys.
///
/// A click on the right half of the slide moves a click on, on the left half
/// a click back. The keys are the arrows, G to open and close the overview,
/// and Escape to close it. A slide's own views have the keys first: Escape on
/// a camera the presenter has moved puts it back.
///
/// Given a talk, it is that talk: G opens its overview, and Escape ends it
/// once nothing else is left to undo. Without one it only steps through the
/// deck, as the preview does.
struct PresentationView<D: Deck>: View {
    let controller: DeckController<D>

    /// The talk, if the deck is being played as one: the one every window of
    /// it shows.
    private let talk: Talk?

    /// What Escape does once nothing in the talk is left for it to undo.
    private let onEnd: (() -> Void)?

    /// Steps through the deck the given controller drives, with no overview.
    ///
    /// - Parameter controller: The presentation state to observe and drive.
    init(controller: DeckController<D>) {
        self.controller = controller
        self.talk = nil
        self.onEnd = nil
    }

    /// Presents the given talk of the deck the controller drives, ended by
    /// Escape.
    ///
    /// - Parameters:
    ///   - controller: The presentation state to observe and drive.
    ///   - talk: The talk, shared by every window it is shown in.
    ///   - onEnd: Called for Escape when a moved camera, the simulator and the
    ///     overview have had theirs, and nothing is being typed in.
    init(controller: DeckController<D>, talk: Talk, onEnd: @escaping () -> Void) {
        self.controller = controller
        self.talk = talk
        self.onEnd = onEnd
    }

    /// Whether the talk's overview is open, as `DeckView` takes it: always
    /// shut without a talk.
    ///
    /// `DeckView` shuts it itself when a cell is picked.
    private var isOverviewPresented: Binding<Bool> {
        guard let talk else {
            return .constant(false)
        }
        return Binding(get: { talk.isOverviewPresented }, set: { talk.isOverviewPresented = $0 })
    }

    /// Whether the talk's simulator is shown over the slides.
    private var isSimulatorPresented: Bool {
        talk?.isSimulatorPresented == true
    }

    /// How the simulator is shown, as the preview's Simulator menu has it.
    @AppStorage(SimulatorStyle.defaultsKey) private var simulatorStyle = SimulatorStyle.overSlides

    /// The deck, with a click and the keys to step through it.
    var body: some View {
        stage
            .deckKeys(controller, talk: talk, onExit: onEnd)
    }

    /// The slides, with the simulator over or beside them while it is shown:
    /// the slides alone where there is none to show, as in the preview.
    @ViewBuilder private var stage: some View {
        if let simulator = talk?.simulator {
            switch simulatorStyle {
            case .overSlides:
                slides
                    .blur(radius: isSimulatorPresented ? 24 : 0)
                    .overlay {
                        SimulatorStage(link: simulator, isPresented: isSimulatorPresented)
                            // Lets clicks through to the slides while it is hidden.
                            .allowsHitTesting(isSimulatorPresented)
                    }
                    .animation(.easeInOut(duration: 0.3), value: isSimulatorPresented)
            case .besideSlides:
                SideBySide(link: simulator, isPresented: isSimulatorPresented) { slides }
            }
        }
        else {
            slides
        }
    }

    private var slides: some View {
        DeckView(controller: controller, isOverviewPresented: isOverviewPresented)
            // The grid is clicked to pick a slide, not to step the talk, and
            // the slides under the simulator are not clicked at all.
            .halfTap(isEnabled: talk?.coversSlides != true) {
                DeckCommand.backward.perform(on: controller, in: talk)
            } onRight: {
                DeckCommand.forward.perform(on: controller, in: talk)
            }
    }
}
