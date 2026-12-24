import SwiftDexPresenter
import SwiftDexSimulator
import SwiftUI

@main
struct SwiftDexExample: App {
    var body: some Scene {
        DeckScenes(deck: MyDeck(), demos: [.simulators])
    }
}
