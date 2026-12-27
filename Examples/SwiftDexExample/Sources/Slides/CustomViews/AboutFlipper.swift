import Foundation
import SwiftDex
import SwiftUI

struct AboutFlipper: StandardLayoutSlide {
    var head: some View {
        Text("Flipper")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            "**Flipper** displays multiple views on the same place."
            HStack {
                Bullets(elementID: .bullets) {
                    "Bengal Cat"
                    "British Shorthair"
                    "Munchkin"
                    "Scottish Fold"
                }
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                Flipper(
                    elementID: .flipper,
                    transition: .opacity,
                    animation: .linear
                ) {
                    Image("bengal_cat", bundle: .module)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .framed()
                    Image("british_shorthair", bundle: .module)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .framed()
                    Image("munchkin", bundle: .module)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .framed()
                    Image("scottish_fold", bundle: .module)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .framed()
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        // The bullets reveal in parallel with a serial timeline on the flipper:
        // fade it in first, then flip through the cats.
        ApplyByItem(.fadeInFromUp, to: .bullets)
            & Apply(.fade, to: .flipper).then(FlipByItem(.flipper))
    }
}

#Preview {
    SlidePreview(slide: AboutFlipper(), deckStyle: MyDeckStyle.self)
}
