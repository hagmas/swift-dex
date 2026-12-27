import SwiftDex
import SwiftUI

struct AboutGif: StandardLayoutSlide {
    var head: some View {
        Text("GifView")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            "**GifView** plays an animated GIF. It loops continuously while visible."
            GifView(name: "cat-chan", bundle: .module)
                .aspectRatio(contentMode: .fit)
                .framed()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 24)
        }
    }
}

#Preview {
    SlidePreview(slide: AboutGif(), deckStyle: MyDeckStyle.self)
}
