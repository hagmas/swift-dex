import SwiftUI

/// A talk's slides with the simulator beside them while it is shown.
struct SideBySide<Slides: View>: View {
    let link: SimulatorLink?
    let isPresented: Bool
    @ViewBuilder let slides: Slides

    var body: some View {
        BesideSlides(isPresented: isPresented) {
            slides
        } demo: {
            SimulatorDeviceView(simulator: link?.connected, isConnecting: link?.device != nil)
                // Made again for another simulator, since its layers are its
                // simulator's for good.
                .id(link?.connected.map(ObjectIdentifier.init))
        } controls: {
            SimulatorControls(simulator: link?.connected)
        }
    }
}
