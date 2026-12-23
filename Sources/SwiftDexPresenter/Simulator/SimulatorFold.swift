/// How a device that folds is folded.
struct SimulatorFold: Equatable {
    enum Screen {
        case inner
        case cover
    }

    /// How far it is open, in degrees: 0 closed, 180 flat.
    ///
    /// It is the angle last asked for, or, until one is, taken from the
    /// screen the device lit when it was connected: closed or open.
    private(set) var hinge: Double = 180

    /// Whether an angle has been asked for, or the device has said which
    /// screen it lit: until then `hinge` is a guess.
    private var knowsHinge = false

    /// Folds it to the given angle, kept between closed and flat.
    mutating func open(to degrees: Double) {
        hinge = min(max(degrees, 0), 180)
        knowsHinge = true
    }

    /// Takes in which screen the device has lit.
    mutating func lit(_ screen: Screen) {
        // Until an angle is asked for, the screen lit says whether it is
        // closed or open.
        if !knowsHinge {
            hinge = screen == .cover ? 0 : 180
            knowsHinge = true
        }
    }
}
