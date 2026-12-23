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

/// A talk's slides with a demo over them, in the middle, while it is shown:
/// the slides are blurred and dimmed behind it.
///
/// The dimming fades in and out over the whole of the slides; only the demo
/// grows as it comes, so no edge of the dimming is seen moving.
struct OverSlides<Slides: View, Shown: View, Controls: View>: View {
    let isPresented: Bool

    @ViewBuilder let slides: Slides

    /// The demo, which is given all but a margin to draw in.
    @ViewBuilder let demo: Shown

    /// The demo's buttons, at the bottom right.
    @ViewBuilder let controls: Controls

    var body: some View {
        slides
            .blur(radius: isPresented ? 24 : 0)
            .overlay {
                GeometryReader { proxy in
                    ZStack {
                        if isPresented {
                            Color.black.opacity(0.35)
                                // Clicks land here, not on the slides under it.
                                .contentShape(Rectangle())
                                .transition(.opacity)
                            demo
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .padding(proxy.size.height * 0.06)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            // Over the demo where they meet.
                            controls
                                .padding(proxy.size.height * 0.03)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                                .transition(.opacity)
                        }
                    }
                }
                // Lets clicks through to the slides while it is hidden.
                .allowsHitTesting(isPresented)
            }
            .animation(.easeInOut(duration: 0.3), value: isPresented)
    }
}
