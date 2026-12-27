import AppKit
import Foundation
import SwiftDex
import SwiftUI

struct Layout2: StandardLayoutSlide {

    @ViewBuilder
    var head: some View {
        "Background"
            .foregroundStyle(.white)
    }

    @ViewBuilder
    var body: some View {
        "The background is positioned beneath the foreground elements and is displayed without any padding."
            .foregroundStyle(.white)
            .frame(maxWidth: 1200, maxHeight: .infinity, alignment: .bottomLeading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var background: some View {
        Image("Image", bundle: .module)
            .resizable()
            // Dark enough for the words on it.
            .overlay(.black.opacity(0.35))
    }
}

#Preview {
    SlidePreview(slide: Layout2(), deckStyle: MyDeckStyle.self)
}
