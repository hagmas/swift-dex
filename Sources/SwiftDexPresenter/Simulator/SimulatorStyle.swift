import SwiftUI

/// How the simulator is shown in a talk, as the presenter chooses in the
/// preview's Simulator menu.
enum SimulatorStyle: String, CaseIterable, Identifiable {
    /// The device in the middle, over the slides blurred and dimmed.
    case overSlides

    /// The slides drawn smaller on the left, the device beside them.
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
