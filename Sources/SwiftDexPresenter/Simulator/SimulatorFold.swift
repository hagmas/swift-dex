/// How a device that folds is folded, and which of its screens it uses so.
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

    /// Whether its outer screen is lit, rather than its inner one.
    private(set) var isCoverLit = false

    /// Whether an angle has been asked for, or the device has said which
    /// screen it lit: until then `hinge` is a guess.
    private var knowsHinge = false

    /// Whether it is folded far enough to be used by its outer screen.
    var usesCover: Bool { hinge < 90 }

    /// The screen that is both lit and the one it is used by as it is folded,
    /// or `nil` while it is part way from one to the other.
    ///
    /// Only this one's orientation may be read: the device turns both its
    /// screens' interfaces as it starts to open or close, before it lights
    /// the other.
    var settledScreen: Screen? {
        guard knowsHinge, isCoverLit == usesCover else {
            return nil
        }
        return isCoverLit ? .cover : .inner
    }

    /// Folds it to the given angle, kept between closed and flat.
    mutating func open(to degrees: Double) {
        hinge = min(max(degrees, 0), 180)
        knowsHinge = true
    }

    /// Takes in which screen the device has lit.
    mutating func lit(_ screen: Screen) {
        isCoverLit = screen == .cover
        // Until an angle is asked for, the screen lit says whether it is
        // closed or open.
        if !knowsHinge {
            hinge = isCoverLit ? 0 : 180
            knowsHinge = true
        }
    }
}
