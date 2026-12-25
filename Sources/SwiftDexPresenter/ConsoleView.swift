import SwiftDex
import SwiftUI

/// The presenter's console: what only the presenter sees of a talk, the
/// slide's notes, the next slide, the talk's clock, and buttons to step
/// the talk and to stop it.
///
/// It shows no slide. The talk is in the window beside it, and is clicked and
/// keyed through there as well as stepped from here.
struct ConsoleView<D: Deck>: View {
    let controller: DeckController<D>

    /// The talk: its overview, opened with G from here too, and its clock.
    let talk: Talk

    /// What the stop button does.
    let onStop: () -> Void

    /// The notes, the next slide and the clock beside them, and the controls
    /// under them all.
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                NotesView(notes: controller.notes)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                VStack(alignment: .leading, spacing: 20) {
                    NextSlidePane(controller: controller)
                    ClockPane(startedAt: talk.startedAt)
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(width: 280)
            }
            Divider()
            controls
                .padding(12)
        }
        .deckKeys(controller, talk: talk, onExit: onStop)
    }

    private func perform(_ command: DeckCommand) {
        command.perform(on: controller, in: talk)
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Button {
                onStop()
            } label: {
                Image(systemName: "stop.fill")
            }
            .help("Stop the talk and go back to the preview")
            Spacer()
            Button {
                perform(.backward)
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
                perform(.forward)
            } label: {
                Image(systemName: "chevron.right")
            }
            .help("A click on")
            Spacer()
            ForEach(talk.demos?.bound ?? []) { demo in
                Toggle(
                    isOn: Binding(get: { talk.isPresenting(demo) }, set: { _ in perform(.toggleDemo(demo.key)) })
                ) {
                    HStack(spacing: 4) {
                        Text("⌘\(demo.key)")
                            .monospacedDigit()
                        Image(systemName: demo.systemImage)
                    }
                }
                .toggleStyle(.button)
                .disabled(!talk.canToggle(demo))
                .help(demo.isThere ? "Show \(demo.name) (⌘\(demo.key))" : "\(demo.name) is not there to show")
            }
        }
    }
}
