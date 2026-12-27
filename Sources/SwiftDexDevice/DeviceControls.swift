import SwiftUI

/// The buttons that move a device, together at the bottom
/// right: for a device that folds, three that fold it closed, half open or
/// open, with a slider over the half-open one,
/// while the pointer is on it, that says how far; for one that has a way
/// back, one that goes back; and for all, one that goes home, and one that turns the device a quarter turn clockwise, as its
/// symbol shows.
package struct DeviceControls: View {
    let device: (any ConnectedDevice)?

    /// What the device is called, such as "simulator".
    let kind: String

    /// How far half open is, in degrees.
    @State private var halfAngle = 135.0

    /// Whether the pointer is over the half-open button or its slider, each.
    @State private var isOverHalf = false
    @State private var isOverSlider = false

    /// Whether the slider is shown: it stays a moment after the pointer
    /// leaves both, so the pointer can cross the gap between them.
    @State private var showsSlider = false

    package init(_ device: (any ConnectedDevice)?, kind: String) {
        self.device = device
        self.kind = kind
    }

    package var body: some View {
        HStack(spacing: 4) {
            if let hinge = device?.hinge {
                foldButton("Closed", systemImage: "iphone.gen3", at: 0, isChosen: hinge == 0)
                foldButton(
                    "Half open",
                    systemImage: "book",
                    at: halfAngle,
                    isChosen: hinge > 0 && hinge < 180
                )
                .onHover { isOverHalf = $0 }
                .overlay(alignment: .bottom) {
                    slider
                        // Above the bar, with a gap.
                        .alignmentGuide(.bottom) { $0[.bottom] + 36 + 6 + 8 }
                }
                foldButton("Open", systemImage: "ipad.landscape", at: 180, isChosen: hinge == 180)
            }
            if let device, device.hasBack {
                Button {
                    device.pressBack()
                } label: {
                    label(systemImage: "chevron.backward", isChosen: false)
                }
                .buttonStyle(.plain)
                .help("Back")
                .accessibilityLabel("Back")
                .disabled(device.frame == nil)
            }
            Button {
                device?.pressHome()
            } label: {
                label(systemImage: "house", isChosen: false)
            }
            .buttonStyle(.plain)
            .help("Home")
            .accessibilityLabel("Home")
            .disabled(device?.frame == nil)
            Button {
                // Animated once the device says it has turned.
                device?.turnClockwise()
            } label: {
                // The symbol turns counterclockwise; its mirror image does not.
                label(systemImage: "rectangle.portrait.rotate", isChosen: false)
                    .scaleEffect(x: -1)
            }
            .buttonStyle(.plain)
            .help("Turn the \(kind)")
            .accessibilityLabel("Turn the \(kind)")
            .disabled(device?.frame == nil)
        }
        .padding(6)
        .glassEffect(.regular, in: .capsule)
        .onChange(of: isOverHalf || isOverSlider) { _, isOver in
            if isOver {
                withAnimation(.easeOut(duration: 0.15)) { showsSlider = true }
            }
        }
        .task(id: isOverHalf || isOverSlider) {
            guard !(isOverHalf || isOverSlider) else {
                return
            }
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else {
                return
            }
            withAnimation(.easeOut(duration: 0.15)) { showsSlider = false }
        }
    }

    private var slider: some View {
        Slider(value: $halfAngle, in: 90...179)
            .frame(width: 160)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .fixedSize()
            .onHover { isOverSlider = $0 }
            .opacity(showsSlider ? 1 : 0)
            .allowsHitTesting(showsSlider)
            .onChange(of: halfAngle) {
                // Followed as it is dragged, with no animation to lag it.
                device?.open(to: halfAngle)
            }
    }

    private func foldButton(_ title: String, systemImage: String, at angle: Double, isChosen: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: DeviceView.foldDuration)) {
                device?.open(to: angle)
            }
        } label: {
            label(systemImage: systemImage, isChosen: isChosen)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func label(systemImage: String, isChosen: Bool) -> some View {
        Image(systemName: systemImage)
            .font(.title3)
            .frame(width: 40, height: 36)
            .background(isChosen ? Color.white.opacity(0.16) : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
    }
}
