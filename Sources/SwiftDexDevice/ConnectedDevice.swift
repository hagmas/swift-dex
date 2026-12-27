import QuartzCore

/// A device while it is connected, as drawing one needs to know it: what
/// shape it is, how it is held, and what is done to it.
///
/// It is a running simulator, say. How its screens are come by, and how a
/// touch, a turn or a fold reaches it, is its own.
@MainActor
package protocol ConnectedDevice: AnyObject, Observable {
    /// The device's shape, once its screen is there to be shown.
    var frame: DeviceFrame? { get }

    /// The quarter turns, clockwise, the device is drawn turned.
    var quarterTurns: Int { get }

    /// How far a device that folds is open, in degrees: 0 closed, 180 flat.
    /// It is `nil` for one that does not fold.
    var hinge: Double? { get }

    /// Shows a screen of the device, live, in the given layer: the outer one
    /// of a device that folds, if `onCover`.
    func addLayer(_ layer: CALayer, onCover: Bool)

    /// The quarter turns, clockwise, the picture of the screen touched is
    /// turned to stand its interface upright: of the outer screen, if
    /// `onCover`.
    func interfaceTurns(onCover: Bool) -> Int

    /// Passes one moment of a touch on to the device, at a point on its
    /// screen given as fractions of its width and height from the top left:
    /// on the outer screen of a device that folds, if `onCover`.
    ///
    /// The edge is the one the touch started from, if any.
    func touch(_ phase: TouchPhase, at location: CGPoint, from edge: ScreenEdge?, onCover: Bool)

    /// Goes home, as the Home button does.
    func pressHome()

    /// Whether it has a way back to what was shown before, as Android's
    /// devices do and Apple's do not.
    var hasBack: Bool { get }

    /// Goes back, as the Back button does, if there is one.
    func pressBack()

    /// Turns the device a quarter turn clockwise.
    func turnClockwise()

    /// Opens a device that folds to the given angle, in degrees: 0 closed,
    /// 180 flat open.
    func open(to degrees: Double)
}

extension ConnectedDevice {
    package var hasBack: Bool { false }

    package func pressBack() {}
}

/// What a finger does at one moment of a touch.
package enum TouchPhase {
    /// It has come down.
    case began

    /// It has moved, still down.
    case moved

    /// It has lifted.
    case ended
}

/// An edge of a screen, as the device draws it.
///
/// A touch that starts from one is a system gesture: from the interface's
/// bottom, a swipe up goes home.
package enum ScreenEdge {
    case top, right, bottom, left
}
