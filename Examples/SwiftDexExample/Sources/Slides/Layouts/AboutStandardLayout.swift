import AppKit
import Foundation
import SwiftDex
import SwiftUI

struct AboutStandardLayout: StandardLayoutSlide {
    @ViewBuilder
    var head: some View {
        "StandardLayoutSlide"
    }

    @ViewBuilder
    var body: some View {
        Bullets {
            "The **StandardLayoutSlide** protocol allows you to write commonly used slide layouts."
            "Includes layout information for the **Head**, **Body**, and **Auxiliary** sections, as well as details like padding."
            "Using the **Slide** protocol, you can also describe layouts from scratch."
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

#Preview {
    SlidePreview(slide: AboutStandardLayout(), deckStyle: MyDeckStyle.self)
}
