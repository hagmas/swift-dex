import Slides
import SwiftDexAndroid
import SwiftDexPresenter
import SwiftDexSimulator
import SwiftUI

/// Presents the example deck: `make example`.
@main
struct TalkApp: App {
    var body: some Scene {
        DeckScenes(
            deck: MyDeck(),
            demos: [
                .simulators,
                .android,
                .web([
                    WebDemo("Swift.org", url: URL(string: "https://www.swift.org")!),
                    WebDemo("Local Server", url: URL(string: "http://localhost:3000")!),
                ]),
            ]
        )
    }
}
