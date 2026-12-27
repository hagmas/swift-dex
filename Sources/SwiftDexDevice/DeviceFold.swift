/// How a device that folds is folded.
package struct DeviceFold: Equatable {
    /// How far it is open, in degrees: 0 closed, 180 flat.
    ///
    /// It is the angle last asked for, or, until one is, as near as the
    /// device says.
    package private(set) var hinge: Double = 180

    /// Whether an angle has been asked for.
    private var isAskedFor = false

    package init() {}

    /// Folds it to the given angle, kept between closed and flat.
    package mutating func open(to degrees: Double) {
        hinge = min(max(degrees, 0), 180)
        isAskedFor = true
    }

    /// Takes in how far the device says it is open, in degrees.
    ///
    /// Once an angle has been asked for, that is kept: the device may say
    /// less, and while it is still on its way there, something else.
    package mutating func found(_ degrees: Double) {
        guard !isAskedFor else {
            return
        }
        hinge = min(max(degrees, 0), 180)
    }
}
