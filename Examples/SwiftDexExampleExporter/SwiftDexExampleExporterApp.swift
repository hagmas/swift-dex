import SwiftDexExport
import SwiftUI

/// Exports the example deck's slides: `make export ARGS="--slide 3"`.
@main
struct SwiftDexExampleExporter: App {
    var body: some Scene {
        DeckExporter(deck: MyDeck())
    }
}
