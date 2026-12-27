import Foundation
import SwiftDex
import SwiftUI

struct Layout1: StandardLayoutSlide {
    @ViewBuilder
    var head: some View {
        "Body + Auxiliary"
    }

    var body: some View {
        section("Body View", tint: .auroraBlue) {
            "The main contents of the slide."
            "Occupies the left half of the slide when an auxiliary view is present."
            "Spans the full width of the slide if no auxiliary view is specified."
        }
    }

    var auxiliary: some View {
        section("Auxiliary View", tint: .auroraRose) {
            "The auxiliary contents of the slide."
            "Occupies the right half of the slide."
        }
    }

    private func section(
        _ title: String,
        tint: Color,
        @BulletsBuilder items: () -> [BulletItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 40) {
            title
                .textStyle(.subtitle)
            Bullets(items: items)
        }
        .padding(60)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panel(tint)
    }
}

#Preview {
    SlidePreview(slide: Layout1(), deckStyle: MyDeckStyle.self)
}
