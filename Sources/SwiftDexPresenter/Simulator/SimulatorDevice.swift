import SimulatorBridge

/// A simulator that is running.
struct SimulatorDevice: Identifiable, Hashable, Sendable {
    /// The device's identifier, as `simctl` lists it.
    let id: String

    /// The name it was given, such as "iPhone 18 Pro".
    let name: String

    /// The system it runs, such as "iOS 27.3".
    let runtimeName: String

    /// Whether it is an iPhone or an iPad.
    let family: SimulatorDeviceFamily

    init(_ device: SDXSimulatorDevice) {
        id = device.udid
        name = device.name
        runtimeName = device.runtimeName
        family = device.family
    }

    init(id: String, name: String, runtimeName: String, family: SimulatorDeviceFamily = .phone) {
        self.id = id
        self.name = name
        self.runtimeName = runtimeName
        self.family = family
    }
}
