import AppKit
import QuartzCore
import SwiftUI

/// A device drawn in layers around its screen, upright, and turned as one.
///
/// The device has depth: its body is a face with slices behind it, and its
/// buttons stand out from its side part way back, so it reads as a solid
/// when it is seen at an angle. A phone or a tablet is one slab, seen from
/// the front. A device that folds is two, one for each half of its inner
/// screen, folded at the hinge between them and seen in perspective; its
/// outer screen is on the back of the half that turns over to close it.
@MainActor
package final class DeviceLayers {
    /// The device, laid out around its middle.
    ///
    /// It flattens what is in it into one picture, in perspective for a
    /// device that folds.
    let layer = CALayer()

    /// The device itself: turned as a whole, with every part keeping its
    /// depth.
    private let device = CATransformLayer()

    /// The slab of a phone or a tablet, or the half of a folding device's
    /// inner screen that stays put as it closes.
    private let still = Slab()

    /// The other half of a folding device's inner screen, which turns over
    /// onto the first to close it, with the outer screen on its back.
    private let turning = Slab()

    /// The outer screen of a device that folds, on the back of `turning`.
    let cover = CALayer()

    private let back = CATransformLayer()
    private let backBody = CAGradientLayer()
    private let backBodyShape = CAShapeLayer()
    private let backRing = CAShapeLayer()
    private let backGlass = CAShapeLayer()
    private var buttons: [CALayer] = []

    /// The holes the cameras look out of, on the inner screen, or the only
    /// one, and on the outer one, so that they turn with them.
    private let camera = CAShapeLayer()
    private let coverCamera = CAShapeLayer()

    /// The device the layers are laid out for, so that its parts are made
    /// only when it changes.
    private var frame: DeviceFrame?

    /// How far open the device was last laid out.
    private var hinge: Double = 180

    /// How many slices give each button its depth.
    private static let buttonSlices = 4

    /// The quarter turns, clockwise, the outer screen stands from the inner
    /// one's frame on a device whose hinge runs across it: it is set across
    /// the half it is on.
    nonisolated package static let coverTurns = -1

    /// The barrel of the hinge, which shows past the spine of a closed device
    /// whose frame has one.
    private let spine = CAGradientLayer()

    /// How far, in points, each half of an open device's inner screen runs
    /// on past the hinge, under or over the other half's.
    ///
    /// Edges are smoothed at any angle but upright, so halves that only met
    /// would let what is behind them through, as a line along the hinge.
    private static let hingeLap: CGFloat = 2

    init() {
        layer.addSublayer(device)
        device.addSublayer(spine)
        device.addSublayer(still.layer)
        // Last, so that turning over it is drawn over the other half.
        device.addSublayer(turning.layer)
        for face in [backBody, backRing, backGlass] {
            face.isDoubleSided = false
            back.addSublayer(face)
        }
        backBody.mask = backBodyShape
        spine.colors = [0.24, 0.5, 0.36].map { shade in
            NSColor(srgbRed: shade - 0.02, green: shade - 0.01, blue: shade + 0.01, alpha: 1).cgColor
        }
        spine.cornerCurve = .continuous
        backRing.fillColor = Slab.ringColor
        backGlass.fillColor = NSColor.black.cgColor
        for hole in [camera, coverCamera] {
            hole.fillColor = NSColor.black.cgColor
            hole.isDoubleSided = false
        }
        // Unrounded and clear: the surface is rounded by its own mask, on
        // each corner as the screen is, and where it is clear the glass
        // shows.
        cover.contentsGravity = .resize
        cover.isDoubleSided = false
        back.addSublayer(cover)
    }

    /// The layers the inner screen, or the only one, may be shown in: both
    /// halves, the second used only by a device that folds.
    var innerScreens: [CALayer] { [still.screen, turning.screen] }

    /// The layers the inner screen, or the only one, is shown in now.
    private var screens: [CALayer] {
        frame?.cover != nil ? [still.screen, turning.screen] : [still.screen]
    }

    /// How far off the eye that sees a folding device in perspective is, as
    /// a multiple of the device's longer side.
    nonisolated private static let eyeDistance: CGFloat = 2.2

    /// Lays the device out for an inner screen of the given width, upright,
    /// opened to the given angle in degrees if it folds, then turns it the
    /// given quarter turns clockwise: a fraction of one part way through a
    /// turn.
    func lay(_ frame: DeviceFrame, screenWidth width: CGFloat, turns: Double, hinge: Double = 180) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if frame != self.frame {
            make(frame)
            self.frame = frame
        }
        self.hinge = hinge
        let height = width * frame.screenAspectRatio
        let radius = width * frame.cornerRadiusFraction
        let bezel = width * frame.bezel
        let band = width * frame.band
        let thickness = width * frame.thickness
        let bodySize = CGSize(width: width + 2 * (bezel + band), height: height + 2 * (bezel + band))
        let bodyRect = CGRect(origin: CGPoint(x: -bodySize.width / 2, y: -bodySize.height / 2), size: bodySize)
        let bodyRadius = radius + bezel + band
        let screenRect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let angle = turns * .pi / 2

        guard let cover = frame.cover else {
            layer.sublayerTransform = CATransform3DIdentity
            spine.isHidden = true
            device.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
            still.lay(
                body: bodyRect,
                screen: screenRect,
                radius: (bodyRadius, radius),
                band: band,
                ring: width * frame.ring,
                hinge: nil,
                thickness: thickness,
                shadowFall: width * 0.02,
                angle: angle
            )
            still.layer.transform = CATransform3DIdentity
            layCamera(frame, screenWidth: width)
            layButtons(frame, body: bodySize, depth: width * frame.buttonDepth, thickness: thickness)
            return
        }

        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / (max(bodySize.width, bodySize.height) * Self.eyeDistance)
        layer.sublayerTransform = perspective
        let isBeside = cover.hinge == .vertical
        // Closing, the device slides toward the half that stays, so that
        // closed it is in the middle.
        let closing = max(0, min(1, 1 - hinge / 90))
        device.transform = CATransform3DTranslate(
            CATransform3DMakeRotation(angle, 0, 0, 1),
            isBeside ? -bodySize.width / 4 * closing : 0,
            isBeside ? 0 : bodySize.height / 4 * closing,
            0
        )
        let tilts = Self.tilts(hinge: hinge)
        // Each half is rounded on its outer side, and square at the hinge
        // while it is open; closing, past upright, its corners at the hinge
        // round as the closed device's are.
        let rounding = frame.spineRounding * closing
        laySpine(frame, cover.hinge, body: bodySize, radius: bodyRadius, screenWidth: width, closing: closing)
        // The half that stays is the upper one, or the right one, of which a
        // book's cover is turned over from the left.
        let outer: CGRectEdge = isBeside ? .maxXEdge : .minYEdge
        let extent = isBeside ? width : height
        let (stillBody, turningBody) = bodyRect.divided(
            atDistance: (isBeside ? bodySize.width : bodySize.height) / 2,
            from: outer
        )
        let (stillScreen, turningScreen) = screenRect.divided(atDistance: extent / 2, from: outer)
        // Where the halves lap they show the same part of the screen, so it
        // does not matter which is in front.
        let lap = Self.hingeLap * (1 - closing)
        let shown = 0.5 + lap / extent
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        for (slab, body, screen, edge, tilt) in [
            (still, stillBody, stillScreen, outer.opposite, -tilts.still),
            (turning, turningBody, turningScreen, outer, tilts.turning),
        ] {
            slab.lay(
                body: body,
                screen: screen.extended(by: lap, past: edge),
                radius: (bodyRadius, radius),
                band: band,
                ring: width * frame.ring,
                hinge: Slab.Hinge(edge: edge, rounding: rounding, lap: lap),
                thickness: thickness,
                shadowFall: width * 0.02,
                angle: angle
            )
            slab.screen.contentsRect = whole.divided(atDistance: shown, from: edge.opposite).slice
            slab.layer.transform = Self.tilt(tilt * .pi / 180, about: cover.hinge)
        }
        layCamera(frame, screenWidth: width)

        // The back: the turning half turned over about its middle, a
        // thickness behind its face, so its hinge is along its far edge,
        // and its glass a band in all round.
        back.bounds = CGRect(origin: .zero, size: turningBody.size)
        back.position = CGPoint(x: turningBody.midX, y: turningBody.midY)
        // Clear of the slab's last slice, which is right at its back: at the
        // same depth, either may be drawn in front, and they flicker as the
        // device turns.
        back.zPosition = -thickness * 1.05
        back.transform = Self.tilt(.pi, about: cover.hinge)
        let backRect = CGRect(origin: .zero, size: turningBody.size)
        let backHinge = Slab.Hinge(edge: outer.opposite, rounding: rounding)
        backBody.frame = backRect
        backBodyShape.path = Slab.path(in: backRect, radius: bodyRadius, hinge: backHinge)
        backRing.isHidden = frame.ring == 0
        for (shape, inset) in [(backRing, band), (backGlass, band + width * frame.ring)] {
            let rect = backRect.insetBy(dx: inset, dy: inset)
            shape.frame = rect
            shape.path = Slab.path(
                in: CGRect(origin: .zero, size: rect.size),
                radius: bodyRadius - inset,
                hingeRadius: max(bodyRadius * rounding - inset, 0),
                hingeEdge: outer.opposite
            )
        }
        let coverWidth = width * cover.screenSize.width / frame.screenSize.width
        self.cover.bounds = CGRect(
            x: 0,
            y: 0,
            width: coverWidth,
            height: cover.screenSize.width > 0 ? coverWidth * cover.screenSize.height / cover.screenSize.width : 0
        )
        self.cover.cornerRadius = coverWidth * cover.cornerRadiusFraction
        self.cover.masksToBounds = cover.cornerRadiusFraction > 0
        self.cover.position = CGPoint(x: backRect.midX, y: backRect.midY)
        self.cover.transform = CATransform3DMakeRotation(CGFloat(cover.turns) * .pi / 2, 0, 0, 1)
        lay(coverCamera, cover.camera, on: self.cover, scale: coverWidth / max(cover.screenSize.width, 1))
    }

    /// Lays the hinge's barrel along the hinge, between the halves, so that
    /// only as much of it as is past their edge shows: none while the device
    /// is open, and more as it closes.
    private func laySpine(
        _ frame: DeviceFrame,
        _ hinge: Axis,
        body: CGSize,
        radius: CGFloat,
        screenWidth width: CGFloat,
        closing: CGFloat
    ) {
        let out = width * frame.spine * closing
        spine.isHidden = out == 0
        // It ends where the corners have begun to round, or it would show
        // past them.
        let inset = 2 * radius * 0.6
        let isBeside = hinge == .vertical
        spine.bounds = CGRect(
            x: 0,
            y: 0,
            width: isBeside ? 2 * out : body.width - inset,
            height: isBeside ? body.height - inset : 2 * out
        )
        spine.position = .zero
        spine.cornerRadius = out * 0.45
        // Across it, as light falls on something round.
        spine.startPoint = .zero
        spine.endPoint = isBeside ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0, y: 0.5)
    }

    /// Turned about a line that runs the given way.
    private static func tilt(_ angle: CGFloat, about hinge: Axis) -> CATransform3D {
        CATransform3DMakeRotation(angle, hinge == .horizontal ? 1 : 0, hinge == .vertical ? 1 : 0, 0)
    }

    /// How far each half of a folding device is turned about its hinge.
    ///
    /// In degrees toward the viewer, opened to the given angle. Down to 90°
    /// the two share the fold; below it the half that stays comes back flat
    /// and the other turns over onto it, as a book closes.
    nonisolated static func tilts(hinge: Double) -> (still: Double, turning: Double) {
        let hinge = min(max(hinge, 0), 180)
        let fold = 180 - hinge
        let still = hinge >= 90 ? fold / 2 : 45 * hinge / 90
        return (still, fold - still)
    }

    /// How large a folding device looks, opened to the given angle, as
    /// fractions of its size lying open: across its hinge, from one outer
    /// edge to the other, half as large when closed; and along its hinge.
    ///
    /// Its outer edges come toward the viewer as it folds, and look larger.
    nonisolated static func apparentSize(hinge: Double) -> (across: CGFloat, along: CGFloat) {
        let tilts = tilts(hinge: hinge)
        // How much larger the outer edge of a half looks, and where it is
        // seen, from the hinge outward.
        func edge(_ tilt: Double) -> (scale: CGFloat, reach: CGFloat) {
            let angle = tilt * .pi / 180
            let scale = 1 / (1 - 0.5 * sin(angle) / eyeDistance)
            return (scale, 0.5 * cos(angle) * scale)
        }
        let still = edge(tilts.still)
        let turning = edge(tilts.turning)
        return (
            // Turned past upright, the turning half is over the other.
            across: turning.reach > 0 ? still.reach + turning.reach : max(still.reach, -turning.reach),
            along: max(1, still.scale, turning.scale)
        )
    }

    /// Whether the outer screen of a folding device faces the viewer: once
    /// the half it is on has turned past upright.
    var showsCover: Bool {
        frame?.cover != nil && Self.tilts(hinge: hinge).turning > 90
    }

    /// The screen at a point in the given layer, as it is drawn now: the
    /// screen's layer, the point on it, and where that is on the surface the
    /// screen is drawn into, as fractions of its width and height.
    func screen(at point: CGPoint, from space: CALayer) -> ScreenPoint? {
        for candidate in shownScreens {
            let onLayer = candidate.convert(point, from: space)
            if candidate.bounds.contains(onLayer) {
                return screenPoint(onLayer, on: candidate)
            }
        }
        return nil
    }

    /// A point in the given layer on the given screen's layer, wherever it
    /// is: on a screen being touched, a finger may slide past its edge.
    func screenPoint(_ point: CGPoint, from space: CALayer, on screen: CALayer) -> ScreenPoint {
        screenPoint(screen.convert(point, from: space), on: screen)
    }

    /// The screens shown now, front first.
    private var shownScreens: [CALayer] {
        showsCover ? [cover] : screens
    }

    private func screenPoint(_ point: CGPoint, on screen: CALayer) -> ScreenPoint {
        var location = ScreenTouch.location(of: point, in: screen.bounds.size)
        // Each half of a folding device's inner screen shows half of one
        // surface.
        if screen !== cover, frame?.cover != nil {
            let shown = screen.contentsRect
            location = CGPoint(x: shown.minX + location.x * shown.width, y: shown.minY + location.y * shown.height)
        }
        return ScreenPoint(layer: screen, point: point, location: location, isCover: screen === cover)
    }

    /// Makes the parts a device has: its buttons, and the outer screen of
    /// one that folds.
    private func make(_ frame: DeviceFrame) {
        buttons.forEach { $0.removeFromSuperlayer() }
        buttons = frame.buttons.flatMap { _ in
            (0..<Self.buttonSlices).map { index in
                let button = CALayer()
                let front = frame.make == .android ? 0.36 : 0.42
                let shade = front - 0.1 * CGFloat(index) / CGFloat(Self.buttonSlices - 1)
                button.backgroundColor = NSColor(white: shade, alpha: 1).cgColor
                button.cornerCurve = .continuous
                return button
            }
        }
        buttons.forEach { still.layer.addSublayer($0) }
        for slab in [still, turning] {
            slab.paint(after: frame.make)
        }
        Slab.paint(backBody, after: frame.make)
        turning.layer.isHidden = frame.cover == nil
        if frame.cover != nil {
            turning.layer.addSublayer(back)
        }
        else {
            back.removeFromSuperlayer()
        }
        still.screen.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    }

    /// Draws the hole in the inner screen, or the only one, on the half of
    /// the screen it is in.
    private func layCamera(_ frame: DeviceFrame, screenWidth width: CGFloat) {
        let place = CGPoint(
            x: (frame.camera?.center.x ?? 0) / max(frame.screenSize.width, 1),
            y: (frame.camera?.center.y ?? 0) / max(frame.screenSize.height, 1)
        )
        let screen = screens.first { $0.contentsRect.contains(place) } ?? still.screen
        let start = CGPoint(
            x: screen.contentsRect.minX * width,
            y: screen.contentsRect.minY * width * frame.screenAspectRatio
        )
        lay(camera, frame.camera, on: screen, scale: width / max(frame.screenSize.width, 1), from: start)
    }

    /// Draws a hole on a screen's layer, which shows the screen from the
    /// given point on, or takes it away if there is none.
    private func lay(
        _ layer: CAShapeLayer,
        _ hole: DeviceFrame.Camera?,
        on screen: CALayer,
        scale: CGFloat,
        from start: CGPoint = .zero
    ) {
        guard let hole else {
            layer.removeFromSuperlayer()
            return
        }
        if layer.superlayer !== screen {
            // Under the dot that shows a touch.
            screen.insertSublayer(layer, at: 0)
        }
        layer.path = CGPath(
            ellipseIn: CGRect(
                x: (hole.center.x - hole.radius) * scale - start.x,
                y: (hole.center.y - hole.radius) * scale - start.y,
                width: 2 * hole.radius * scale,
                height: 2 * hole.radius * scale
            ),
            transform: nil
        )
    }

    private func layButtons(_ frame: DeviceFrame, body bodySize: CGSize, depth: CGFloat, thickness: CGFloat) {
        for (index, button) in buttons.enumerated() {
            let shape = frame.buttons[index / Self.buttonSlices]
            let isAcross = shape.edge == .top || shape.edge == .bottom
            let side = isAcross ? bodySize.width : bodySize.height
            let length = side * shape.length
            // Along the side from its top or left end, and half of it hidden
            // in the body.
            let along = side * (shape.start + shape.length / 2) - side / 2
            let out: CGFloat =
                switch shape.edge {
                case .top: -bodySize.height / 2
                case .bottom: bodySize.height / 2
                case .leading: -bodySize.width / 2
                default: bodySize.width / 2
                }
            button.bounds = CGRect(
                x: 0,
                y: 0,
                width: isAcross ? length : 2 * depth,
                height: isAcross ? 2 * depth : length
            )
            button.position = isAcross ? CGPoint(x: along, y: out) : CGPoint(x: out, y: along)
            button.cornerRadius = depth
            // Through the middle of the body's depth, so it stands on the
            // side.
            let slice = CGFloat(index % Self.buttonSlices)
            button.zPosition = -thickness * (0.25 + 0.5 * slice / CGFloat(Self.buttonSlices - 1))
        }
    }
}

extension CGRectEdge {
    fileprivate var opposite: CGRectEdge {
        switch self {
        case .minXEdge: .maxXEdge
        case .minYEdge: .maxYEdge
        case .maxXEdge: .minXEdge
        case .maxYEdge: .minYEdge
        }
    }
}

extension CGRect {
    /// The rectangle grown past one edge only.
    fileprivate func extended(by length: CGFloat, past edge: CGRectEdge) -> CGRect {
        switch edge {
        case .minXEdge: CGRect(x: minX - length, y: minY, width: width + length, height: height)
        case .minYEdge: CGRect(x: minX, y: minY - length, width: width, height: height + length)
        case .maxXEdge: CGRect(x: minX, y: minY, width: width + length, height: height)
        case .maxYEdge: CGRect(x: minX, y: minY, width: width, height: height + length)
        }
    }
}

/// Where a point is on a screen of a drawn device.
struct ScreenPoint {
    /// The layer the screen is shown in, and the point in it.
    let layer: CALayer
    let point: CGPoint

    /// Where it is on the surface the screen is drawn into, as fractions of
    /// its width and height from the top left.
    let location: CGPoint

    /// Whether it is on the outer screen of a device that folds.
    let isCover: Bool
}

/// One slab of a device: its metal face, the black glass on it, its screen,
/// and slices behind it for its depth, with its shadow.
///
/// Every part stands at its depth by its `zPosition`, which orders it among
/// the others as well. The face, the glass and the screen are seen only from
/// the front, so a slab turned over shows what is on its back. Each is
/// rounded by a path, so that a half of a device that folds can be rounded
/// less at its hinge than at its other corners.
@MainActor
private final class Slab {
    /// The edge of a half of a device that folds that is at its hinge, and
    /// how round its corners there are, as a fraction of the others: 0
    /// square, as it is while the device is open.
    struct Hinge {
        var edge: CGRectEdge
        var rounding: CGFloat

        /// How far the screen runs on past the hinge.
        ///
        /// The glass runs on half as far, and the body not at all, so that
        /// each covers the edge of the one below it.
        var lap: CGFloat = 0
    }

    let layer = CATransformLayer()
    let screen = CALayer()
    private let screenShape = CAShapeLayer()
    private let shadow = CALayer()
    private let body = CAGradientLayer()
    private let bodyShape = CAShapeLayer()
    private let ring = CAShapeLayer()
    private let glass = CAShapeLayer()
    private var slices: [CAShapeLayer] = []

    /// The darker metal inside the band, for a make that has it.
    static let ringColor = NSColor(srgbRed: 0.337, green: 0.345, blue: 0.361, alpha: 1).cgColor

    /// How many slices give the body its depth.
    private static let sliceCount = 10

    init() {
        shadow.shadowColor = NSColor.black.cgColor
        shadow.shadowOpacity = 0.45
        layer.addSublayer(shadow)
        for _ in 0..<Self.sliceCount {
            let slice = CAShapeLayer()
            slices.append(slice)
            layer.addSublayer(slice)
        }
        body.mask = bodyShape
        ring.fillColor = Self.ringColor
        glass.fillColor = NSColor.black.cgColor
        // Clear, as the glass behind it is black: black of its own would
        // darken its smoothed edge at a hinge.
        screen.contentsGravity = .resize
        screen.mask = screenShape
        for face in [body, ring, glass, screen] {
            face.isDoubleSided = false
            layer.addSublayer(face)
        }
    }

    /// Paints the metal as a make's is.
    func paint(after make: DeviceMake) {
        Self.paint(body, after: make)
        let front = make == .android ? 0.27 : 0.34
        for (index, slice) in slices.enumerated() {
            let shade = front - 0.14 * CGFloat(index) / CGFloat(Self.sliceCount - 1)
            slice.fillColor = NSColor(white: shade, alpha: 1).cgColor
        }
    }

    /// Paints a layer as the metal band of a device.
    static func paint(_ body: CAGradientLayer, after make: DeviceMake) {
        let colors: [NSColor] =
            switch make {
            case .apple: [0.6, 0.34, 0.55].map { NSColor(white: $0, alpha: 1) }
            case .android:
                // A little blue, as graphite is.
                [0.55, 0.4, 0.51].map { NSColor(srgbRed: $0 - 0.02, green: $0 - 0.01, blue: $0 + 0.01, alpha: 1) }
            }
        body.colors = colors.map(\.cgColor)
        body.startPoint = CGPoint(x: 0, y: 0)
        body.endPoint = CGPoint(x: 1, y: 1)
    }

    /// A rectangle rounded with continuous corners of the given radius, those
    /// at a hinge as it says.
    static func path(in rect: CGRect, radius: CGFloat, hinge: Hinge?) -> CGPath {
        path(
            in: rect,
            radius: radius,
            hingeRadius: radius * (hinge?.rounding ?? 1),
            hingeEdge: hinge?.edge
        )
    }

    /// A rectangle rounded with continuous corners of the given radius, but
    /// those along the given edge, which are of the hinge's radius.
    static func path(in rect: CGRect, radius: CGFloat, hingeRadius: CGFloat, hingeEdge: CGRectEdge?) -> CGPath {
        func corner(_ edges: CGRectEdge...) -> CGFloat {
            hingeEdge.map(edges.contains) == true ? hingeRadius : radius
        }
        return UnevenRoundedRectangle(
            topLeadingRadius: corner(.minYEdge, .minXEdge),
            bottomLeadingRadius: corner(.maxYEdge, .minXEdge),
            bottomTrailingRadius: corner(.maxYEdge, .maxXEdge),
            topTrailingRadius: corner(.minYEdge, .maxXEdge),
            style: .continuous
        )
        .path(in: rect)
        .cgPath
    }

    /// Lays the slab out: its body over the given rectangle, its glass a
    /// band in, and its screen over the given rectangle, each rounded as
    /// `hinge` says at a hinge, if it is a half of a device that folds; its
    /// shadow falling `shadowFall` down the screen when the device is turned
    /// `angle`.
    func lay(
        body rect: CGRect,
        screen screenRect: CGRect,
        radius: (body: CGFloat, screen: CGFloat),
        band: CGFloat,
        ring ringWidth: CGFloat,
        hinge: Hinge?,
        thickness: CGFloat,
        shadowFall: CGFloat,
        angle: CGFloat
    ) {
        let bounds = CGRect(origin: .zero, size: rect.size)
        let bodyPath = Self.path(in: bounds, radius: radius.body, hinge: hinge)
        for (index, slice) in slices.enumerated() {
            slice.frame = rect
            slice.path = bodyPath
            slice.zPosition = -thickness * CGFloat(index + 1) / CGFloat(Self.sliceCount)
        }
        body.frame = rect
        bodyShape.path = bodyPath
        ring.isHidden = ringWidth == 0
        for (shape, inset) in [(ring, band), (glass, band + ringWidth)] {
            // It runs on across the hinge: it is inset only on the other
            // sides.
            var inner = rect.insetBy(dx: inset, dy: inset)
            if let hinge {
                inner = inner.extended(by: inset + hinge.lap / 2, past: hinge.edge)
            }
            shape.frame = inner
            shape.path = Self.path(
                in: CGRect(origin: .zero, size: inner.size),
                radius: radius.body - inset,
                hingeRadius: max(radius.body * (hinge?.rounding ?? 1) - inset, 0),
                hingeEdge: hinge?.edge
            )
        }
        screen.frame = screenRect
        screenShape.path = Self.path(
            in: CGRect(origin: .zero, size: screenRect.size),
            radius: radius.screen,
            hinge: hinge
        )
        shadow.frame = rect
        shadow.zPosition = -thickness
        shadow.shadowPath = bodyPath
        shadow.shadowRadius = shadowFall * 3
        shadow.shadowOffset = CGSize(width: shadowFall * sin(angle), height: shadowFall * cos(angle))
    }
}
