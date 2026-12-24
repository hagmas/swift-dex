import SwiftDex
import SwiftUI

/// A deck before it is played: every slide in a list, the one chosen played a
/// click at a time, and its notes, with the button that starts the talk.
struct PreviewView<D: Deck>: View {
    let session: DeckSession<D>

    @Environment(\.openWindow) private var openWindow

    private var controller: DeckController<D> {
        session.controller
    }

    var body: some View {
        NavigationSplitView {
            slideList
                .navigationSplitViewColumnWidth(min: 160, ideal: 200, max: 320)
        } detail: {
            VStack(spacing: 0) {
                PresentationView(controller: controller)
                    .aspectRatio(D.deckStyle.slideSize, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .shadow(radius: 2)
                    .padding(20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                NotesView(notes: controller.notes)
                    .frame(height: 140)
            }
            .background(.background.secondary)
        }
        .toolbar {
            ToolbarItem {
                Button("Key Bindings", systemImage: "keyboard") {
                    openWindow(id: DeckWindow.keyBindings.rawValue)
                }
                .help("What each key does in the talk, and the demos to show with 1 to 9")
            }
            ToolbarItem(placement: .primaryAction) {
                playButton
            }
        }
        // Connects to the demos bound to a key, before the talk.
        .task {
            await session.demos.watch()
        }
    }

    private var slideList: some View {
        List(
            0..<controller.slideCount,
            id: \.self,
            selection: Binding(
                get: { controller.slideNumber },
                set: { number in
                    // Clicking the selected row again leaves the slide as it is.
                    if let number, number != controller.slideNumber {
                        controller.randomAccess(slideNumber: number)
                    }
                }
            )
        ) { number in
            HStack(alignment: .top, spacing: 8) {
                Text("\(number + 1)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 24, alignment: .trailing)
                thumbnail(number)
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private func thumbnail(_ number: Int) -> some View {
        Group {
            if let image = controller.thumbnails[number] {
                Image(nsImage: image)
                    .resizable()
            }
            else {
                Color.gray.opacity(0.2)
            }
        }
        .aspectRatio(D.deckStyle.slideSize, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    /// Plays in a window, or opens the menu of where else to play.
    private var playButton: some View {
        Menu {
            Button("Play in a Window") {
                session.play()
            }
            // On an external display, full screen: to come.
            Button("Play on External Display") {}
                .disabled(true)
        } label: {
            Label("Play", systemImage: "play.fill")
        } primaryAction: {
            session.play()
        }
        .help("Play the talk from this slide")
    }
}

/// A slide's notes, as the presenter reads them.
struct NotesView: View {
    let notes: String

    var body: some View {
        ScrollView {
            Group {
                if notes.isEmpty {
                    Text("No notes")
                        .foregroundStyle(.tertiary)
                }
                else {
                    // Through LocalizedStringKey, so inline Markdown is drawn.
                    Text(LocalizedStringKey(notes))
                }
            }
            .font(.title3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }
}
