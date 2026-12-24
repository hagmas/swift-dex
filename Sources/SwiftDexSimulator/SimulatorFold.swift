import SimulatorBridge

/// How a device that folds is folded.
struct SimulatorFold: Equatable {
    /// How far it is open, in degrees: 0 closed, 180 flat.
    ///
    /// It is the angle last asked for, or, until one is, as near as the
    /// device says.
    private(set) var hinge: Double = 180

    /// Whether an angle has been asked for.
    private var isAskedFor = false

    /// Folds it to the given angle, kept between closed and flat.
    mutating func open(to degrees: Double) {
        hinge = min(max(degrees, 0), 180)
        isAskedFor = true
    }

    /// Takes in how far the device says it is open.
    ///
    /// Once an angle has been asked for, that is kept: the device says less,
    /// and while it is still on its way there, something else.
    mutating func found(_ state: SimulatorFoldState) {
        guard !isAskedFor else {
            return
        }
        switch state {
        case .closed: hinge = 0
        case .partlyOpen: hinge = 135
        case .flat: hinge = 180
        }
    }
}
