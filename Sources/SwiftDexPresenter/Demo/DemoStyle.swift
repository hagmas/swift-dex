import SwiftUI

/// How a demo is shown in a talk, as the presenter chooses in the key
/// bindings window.
enum DemoStyle: String, CaseIterable, Identifiable {
    /// The demo in the middle, over the slides blurred and dimmed.
    case overSlides

    /// The slides drawn smaller on the left, the demo beside them.
    case besideSlides

    /// Where the choice is kept, from one launch to the next.
    static let defaultsKey = "SwiftDexSimulatorStyle"

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .overSlides: "Over the Slides"
        case .besideSlides: "Beside the Slides"
        }
    }
}
