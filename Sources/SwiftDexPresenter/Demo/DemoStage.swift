import SwiftUI

/// A talk's slides, with a demo over or beside them while it is shown.
struct DemoStage<Slides: View>: View {
    /// The demo to show, or `nil` while there is none.
    let demo: (any Demo)?
    let style: DemoStyle
    let isPresented: Bool
    @ViewBuilder let slides: Slides

    var body: some View {
        switch style {
        case .overSlides:
            OverSlides(isPresented: isPresented) {
                slides
            } demo: {
                shown
            } controls: {
                controls
            }
        case .besideSlides:
            BesideSlides(isPresented: isPresented) {
                slides
            } demo: {
                shown
            } controls: {
                controls
            }
        }
    }

    // A demo's views are made again for another demo, even one of its kind.

    @ViewBuilder private var shown: some View {
        if let demo {
            AnyView(demo.body)
                .id(demo.id)
        }
    }

    @ViewBuilder private var controls: some View {
        if let demo {
            AnyView(demo.controls)
                .id(demo.id)
        }
    }
}
