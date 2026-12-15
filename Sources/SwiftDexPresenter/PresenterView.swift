import SwiftDex
import SwiftUI

/// The presenter's window while a talk is played in the deck's own window:
/// the slide's notes, and buttons to step the talk and to stop it.
///
/// It shows no slide. The talk is in the window beside it, and is clicked and
/// keyed through there as well as stepped from here.
public struct PresenterView<D: Deck>: View {
    let controller: DeckController<D>
    private let isOverviewPresented: Binding<Bool>?
    private let onStop: (() -> Void)?

    /// Shows the talk the given controller drives.
    ///
    /// - Parameters:
    ///   - controller: The presentation state to observe and drive.
    ///   - isOverviewPresented: Whether the talk's overview is open, which G
    ///     opens and closes from here too. Without it G does nothing.
    ///   - onStop: What the stop button does. Without it there is no stop
    ///     button.
    public init(
        controller: DeckController<D>,
        isOverviewPresented: Binding<Bool>? = nil,
        onStop: (() -> Void)? = nil
    ) {
        self.controller = controller
        self.isOverviewPresented = isOverviewPresented
        self.onStop = onStop
    }

    /// The notes, with the controls under them.
    public var body: some View {
        VStack(spacing: 0) {
            NotesView(notes: controller.notes)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            controls
                .padding(12)
        }
        .deckKeys(controller, isOverviewPresented: isOverviewPresented, onExit: onStop)
    }

    private var controls: some View {
        HStack(spacing: 16) {
            if let onStop {
                Button {
                    onStop()
                } label: {
                    Image(systemName: "stop.fill")
                }
                .help("Stop the talk and go back to the preview")
            }
            Spacer()
            Button {
                controller.backward()
            } label: {
                Image(systemName: "chevron.left")
            }
            .help("A click back")
            Text(
                "Slide \(controller.slideNumber + 1) of \(controller.slideCount), "
                    + "click \(controller.currentClick) of \(controller.totalClicks)"
            )
            .monospacedDigit()
            .frame(minWidth: 200)
            Button {
                controller.forward()
            } label: {
                Image(systemName: "chevron.right")
            }
            .help("A click on")
            Spacer()
        }
    }
}
