import Foundation
import SwiftDex
import SwiftUI

struct Title: StandardLayoutSlide {
    let title: String

    /// The number of the chapter it opens, or `nil` for the deck's own title.
    var chapter: Int?

    var body: some View {
        Text(title)
            .font(.system(size: chapter == nil ? 160 : 128, weight: .semibold))
            .tracking(-3)
            .foregroundStyle(.white)
            // Over the title rather than in a stack with it, so that the title alone is centered.
            .overlay(alignment: .topLeading) {
                // The guide goes outside the `if`: from inside it, it does not reach the overlay.
                number
                    .alignmentGuide(.top) { $0[.bottom] + 28 }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.leading, 40)
    }

    @ViewBuilder
    private var number: some View {
        if let chapter {
            Text(chapter, format: .number.precision(.integerLength(2)))
                .font(.system(size: 44, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize()
        }
    }
}

#Preview {
    SlidePreview(slide: Title(title: "Introducing SwiftDex"), deckStyle: MyDeckStyle.self)
}
