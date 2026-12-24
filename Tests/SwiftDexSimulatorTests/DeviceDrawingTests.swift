import Metal
import QuartzCore
import XCTest

@testable import SwiftDexSimulator

/// Draws a device as Core Animation does, to see which of its layers comes
/// out in front.
@MainActor
final class DeviceDrawingTests: XCTestCase {
    private let duo = DeviceFrame(
        family: .phone,
        screenSize: CGSize(width: 2007, height: 2853),
        cornerRadiusFraction: 0.05,
        cover: DeviceFrame.Cover(screenSize: CGSize(width: 1398, height: 2034))
    )

    // The parts of a device are ordered by their depth, so two at the same
    // depth may swap from one frame of a turn to the next, and flicker.

    func test_aClosedDevice_showsItsOuterScreen_inEveryFrameOfATurn() throws {
        let device = DeviceLayers()
        device.cover.backgroundColor = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        let canvas = try Canvas(device)
        var hidden: [String] = []
        for frame in turn(steps: 45) {
            frame.lay(device, as: duo, hinge: 0)
            let middle = canvas.draw(CGRect(x: Canvas.side / 2, y: Canvas.side / 2, width: 1, height: 1))[0]
            if middle.green < 240 || middle.blue > 20 {
                hidden.append("turned \(frame.turns)")
            }
        }
        XCTAssertEqual(hidden, [])
    }

    // The inner screen is in two halves, whose edges are smoothed at any
    // angle but upright: what is behind them must not show between them.

    func test_anOpenDevice_showsNoLineAtItsHinge_inEveryFrameOfATurn() throws {
        XCTAssertEqual(try pointsAtHinge(darkerThan: 250, openedTo: 180).max(), 0)
    }

    // Folded, the halves cross at the hinge, where Core Animation cuts them:
    // a faint crease is left, and a stray point, but no line.

    func test_aFoldedDevice_showsNoDarkLineAtItsHinge_inEveryFrameOfATurn() throws {
        for hinge in [179.0, 150, 120] {
            let most = try XCTUnwrap(pointsAtHinge(darkerThan: 200, openedTo: hinge).max())
            XCTAssertLessThan(most, 3, "opened to \(hinge)")
        }
    }

    /// How many points around the hinge are darker than the given level, in
    /// each frame of a turn, while the inner screen is all white.
    private func pointsAtHinge(darkerThan level: UInt8, openedTo hinge: Double) throws -> [Int] {
        let device = DeviceLayers()
        let white = try XCTUnwrap(Self.white)
        device.innerScreens.forEach { $0.contents = white }
        let canvas = try Canvas(device)
        // Well inside the screen, and across the hinge however the device is
        // turned.
        let side = 40
        let origin = (Canvas.side - side) / 2
        return turn(steps: 12).map { frame in
            frame.lay(device, as: duo, hinge: hinge)
            return canvas.draw(CGRect(x: origin, y: origin, width: side, height: side))
                .count { $0.green < level }
        }
    }

    private static let white: CGImage? = {
        let context = CGContext(
            data: nil,
            width: 200,
            height: 284,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: 200, height: 284))
        return context?.makeImage()
    }()

    /// The frames of six quarter turns, one after another.
    ///
    /// The device stands off the pixels, as the middle of a window may be,
    /// and grows or shrinks to fit as it turns.
    private func turn(steps: Int) -> [Frame] {
        (0..<6).flatMap { quarter in
            let upright = 313.37 + 11.13 * Double(quarter)
            let sideways = 441.71 + 7.9 * Double(quarter)
            return (0...steps).map { step in
                let time = Double(step) / Double(steps)
                let turned = time * time * (3 - 2 * time)
                let across = quarter.isMultiple(of: 2) ? turned : 1 - turned
                return Frame(
                    middle: CGPoint(x: 450.25 + 0.37 * Double(quarter), y: 449.6 + 0.21 * Double(quarter)),
                    width: upright + (sideways - upright) * across,
                    turns: Double(quarter % 4) + turned
                )
            }
        }
    }
}

/// How a device stands in one frame of a turn.
private struct Frame {
    let middle: CGPoint
    let width: CGFloat
    let turns: Double

    @MainActor
    func lay(_ device: DeviceLayers, as frame: DeviceFrame, hinge: Double) {
        device.layer.position = middle
        device.lay(frame, screenWidth: width, turns: turns, hinge: hinge)
    }
}

private struct Pixel {
    let blue: UInt8
    let green: UInt8
}

/// Somewhere to draw a device without a window.
@MainActor
private final class Canvas {
    static let side = 900

    private let texture: MTLTexture
    private let queue: MTLCommandQueue
    private let renderer: CARenderer

    init(_ device: DeviceLayers) throws {
        let gpu = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: Self.side,
            height: Self.side,
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        texture = try XCTUnwrap(gpu.makeTexture(descriptor: descriptor))
        queue = try XCTUnwrap(gpu.makeCommandQueue())
        let space = CALayer()
        space.frame = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
        space.addSublayer(device.layer)
        renderer = CARenderer(mtlTexture: texture, options: [kCARendererMetalCommandQueue: queue])
        renderer.layer = space
        renderer.bounds = space.bounds
    }

    /// Draws the device as it is laid out now, and reads the given pixels.
    func draw(_ rect: CGRect) -> [Pixel] {
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        // The renderer does not say when the GPU has drawn it, but what is
        // sent after it on its queue is done after it.
        let last = queue.makeCommandBuffer()
        last?.commit()
        last?.waitUntilCompleted()
        let width = Int(rect.width)
        let height = Int(rect.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(
            &bytes,
            bytesPerRow: width * 4,
            from: MTLRegionMake2D(Int(rect.minX), Int(rect.minY), width, height),
            mipmapLevel: 0
        )
        return stride(from: 0, to: bytes.count, by: 4).map { Pixel(blue: bytes[$0], green: bytes[$0 + 1]) }
    }
}
