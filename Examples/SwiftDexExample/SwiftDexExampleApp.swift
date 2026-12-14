import SwiftDexPresenter
import SwiftUI

@main
struct SwiftDexExample: App {
    var body: some Scene {
        WindowGroup {
            PresentationView(deck: MyDeck())
        }
    }
}
