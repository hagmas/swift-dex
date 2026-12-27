import SwiftDex
import SwiftUI

struct AboutHighlight: StandardLayoutSlide {
    @ViewBuilder
    var head: some View {
        "Apply Highlight"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            "The **Highlight** Action allows you to highlight an element by darkening or lightening the surrounding area."
            HStack(spacing: 40) {
                card("Write", "A slide is a SwiftUI view, with everything one can do.", tint: .auroraBlue)
                Element(.element(0)) {
                    card("Click", "An action says what changes, and which element it changes.", tint: .auroraViolet)
                }
                card("Present", "The deck plays in a window, with your notes in another.", tint: .auroraRose)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func card(_ title: String, _ text: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            title
                .textStyle(.subtitle)
            Text(text)
            Spacer(minLength: 0)
        }
        .padding(48)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 420)
        .panel(tint)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Highlight(.dark, to: .element(0))
    }
}

#Preview {
    SlidePreview(slide: AboutHighlight(), deckStyle: MyDeckStyle.self)
}
