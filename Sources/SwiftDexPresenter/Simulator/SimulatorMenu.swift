import SwiftUI

/// The menu a simulator is connected from, before the talk: the simulators
/// that are running, the one connected ticked, and how it is shown.
struct SimulatorMenu: View {
    let link: SimulatorLink

    @AppStorage(SimulatorStyle.defaultsKey) private var style = SimulatorStyle.overSlides

    var body: some View {
        Menu {
            if link.devices.isEmpty {
                Text(link.problem ?? "No simulator is running")
            }
            ForEach(link.devices) { device in
                Toggle(
                    isOn: Binding(
                        get: { link.device == device },
                        set: { isOn in
                            if isOn {
                                Task { await link.connect(device) }
                            }
                            else {
                                link.disconnect()
                            }
                        }
                    )
                ) {
                    Text("\(device.name) (\(device.runtimeName))")
                }
            }
            // Chosen before a simulator is connected as well as after.
            Picker("Show", selection: $style) {
                ForEach(SimulatorStyle.allCases) { style in
                    Text(style.title)
                }
            }
            .pickerStyle(.inline)
            if link.device != nil {
                Divider()
                Button("Disconnect") {
                    link.disconnect()
                }
            }
        } label: {
            Label(link.device?.name ?? "Simulator", systemImage: link.device == nil ? "iphone.slash" : "iphone")
                .labelStyle(.titleAndIcon)
        }
        .help("The simulator to show in the talk, with S")
    }
}
