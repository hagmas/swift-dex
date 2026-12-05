import SwiftDexRecorder
import SwiftUI

/// Records the example deck's slides to movies: `make record ARGS="--slide 3"`.
@main
struct SwiftDexExampleRecorder: App {
    var body: some Scene {
        DeckRecorder(deck: MyDeck())
    }
}
