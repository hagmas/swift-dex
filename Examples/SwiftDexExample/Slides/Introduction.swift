import SwiftDex
import SwiftUI

struct Introduction: StandardLayoutSlide {
    @ViewBuilder
    var head: some View {
        "What is SwiftDex"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            "**SwiftDex** is a framework for describing presentations in SwiftUI."
            Bullets(elementID: .bullets) {
                "Supports custom views, such as **Bullets**, **Code**, or **Flipper**."
                "Supports animations with simple syntax."
                "Flexible layouts."
            }
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            Spacer()
        }
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        ApplyByItem(.fadeInFromUp, to: .bullets)
    }

    var notes: String {
        """
        - One line on what SwiftDex is: slides written as SwiftUI.
        - Each click brings in the next point.
        - Mention that `Bullets`, `Code` and `Flipper` come later.
        """
    }
}

#Preview {
    SlidePreview(slide: Introduction(), deckStyle: MyDeckStyle.self)
}
