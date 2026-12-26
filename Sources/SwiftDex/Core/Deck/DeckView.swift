import SwiftUI

/// `DeckView` is a View for displaying a Deck.
///
/// It draws the deck as its `DeckController` says: the slide, and the click
/// within it. It does not move the presentation itself — keys and taps that
/// step through a talk belong to whatever hosts it, such as
/// SwiftDexPresenter's `PresentationView`, which calls the controller's
/// `forward()` and `backward()`. What it does answer is input on what it
/// draws: a click on a cell of the overview, the trackpad on a slide's camera.
///
/// It draws the grid overview too, but whether the overview is open is not
/// the controller's to say: it is the host's, given as a binding, as a sheet
/// is given `isPresented`. A host with no overview, such as a preview, gives
/// none. A click on a cell jumps to its slide and shuts the overview.
///
/// Pass your own controller to share one presentation between multiple views
/// (or windows), or use the convenience initializer to let the view create a
/// private controller.
public struct DeckView<T: Deck>: View {
    // A view's init runs on every parent body evaluation, so a privately owned
    // controller must live in @State to survive; an external one is held as a
    // plain reference. Each initializer sets exactly one of the two.
    private let externalController: DeckController<T>?
    @State private var ownedController: DeckController<T>?
    private let isOverviewPresented: Binding<Bool>

    var controller: DeckController<T> {
        // swift-format-ignore: NeverForceUnwrap
        externalController ?? ownedController!
    }

    /// Initializes a `DeckView` with the specified deck.
    ///
    /// This initializer creates a `DeckView` instance with a private controller.
    /// - Parameter deck: The deck to be displayed in this view.
    @MainActor
    public init(deck: T) {
        self.externalController = nil
        self._ownedController = State(initialValue: DeckController(deck: deck))
        self.isOverviewPresented = .constant(false)
    }

    /// Initializes a `DeckView` driven by the given controller.
    ///
    /// Multiple views observing the same controller stay in sync: advancing the
    /// presentation in one advances all of them.
    ///
    /// - Parameters:
    ///   - controller: The presentation state to observe and drive.
    ///   - isOverviewPresented: Whether the grid overview is open. Without it
    ///     there is none.
    public init(
        controller: DeckController<T>,
        isOverviewPresented: Binding<Bool> = .constant(false)
    ) {
        self.externalController = controller
        self._ownedController = State(initialValue: nil)
        self.isOverviewPresented = isOverviewPresented
    }

    /// The body of the `DeckView` view.
    public var body: some View {
        ScaleEffectView(size: T.deckStyle.slideSize) {
            OverviewStage(controller: controller, isPresented: isOverviewPresented) {
                presentation
            }
        }
        .environment(\.fontStyle, T.deckStyle.fontStyle)
        .environment(\.colorStyle, T.deckStyle.colorStyle)
        .environment(\.slideSize, T.deckStyle.slideSize)
        .environment(\.slideValueStore, controller.slideValueStore)
    }
}

// MARK: - Slide rendering

private extension DeckView {
    /// The live presentation surface: the current slide, transitioning
    /// between slides.
    ///
    /// The clip belongs to a frame that stays put, not to the slide: a push
    /// slides the slides in and out by a whole width, and each would carry a
    /// clip of its own along with it, out over the letterbox and whatever is
    /// beside the deck.
    var presentation: some View {
        ZStack {
            // Beside the slide, not behind it with `background`, which would
            // travel with the slide through its transition.
            if hasBackground {
                DeckBackground(controller: controller, slideNumber: controller.slideNumber)
                    // A slide on its way out is drawn under its siblings
                    // otherwise, this one included.
                    .zIndex(-1)
            }
            else {
                // Behind the slides too, and still: while one pushes another
                // out, the seam between them falls within a pixel, and what is
                // behind the deck would show through it as a thin line.
                T.deckStyle.colorStyle.backgroundColor
                    .zIndex(-1)
            }
            currentView
                .background {
                    // With nothing of the deck's own to show through it, a
                    // slide is opaque, and covers the one it pushes out.
                    if !hasBackground {
                        T.deckStyle.colorStyle.backgroundColor
                    }
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    var currentView: some View {
        @Bindable var controller = controller
        return flow[controller.slideNumber].0.createView(state: $controller.state)
            .transition(transition)
            .id(controller.slideID)
    }

    /// Whether the deck has a `background(at:)` of its own.
    var hasBackground: Bool {
        T.Background.self != EmptyView.self
    }

    var slideNumber: Int {
        controller.slideNumber
    }

    var flow: [(any Slide, SlideTransition)] {
        controller.flow
    }

    var transition: AnyTransition {
        let insertion = flow[slideNumber].1.transition
        let removal = slideNumber + 1 < flow.count ? flow[slideNumber + 1].1.transition : .identity
        return AnyTransition.asymmetric(
            insertion: insertion,
            removal: removal
        )
    }
}
