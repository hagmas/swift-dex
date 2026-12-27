import AppKit
import Metal
import QuartzCore

/// Draws the aurora with Metal, into a layer or into an image.
@MainActor
final class AuroraRenderer {
    /// One for every aurora there is: the shader is compiled once.
    static let shared = AuroraRenderer()

    /// The size it is drawn at, whatever size it is shown at.
    ///
    /// It is soft enough to be enlarged.
    static let size = CGSize(width: 1920, height: 1080)

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    private struct Uniforms {
        var size: SIMD2<Float>
        var time: Float
        var progress: Float
    }

    /// `nil` on a Mac without Metal, where there is no aurora.
    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            return nil
        }
        do {
            let library = try device.makeLibrary(source: auroraShader, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "auroraVertex")
            descriptor.fragmentFunction = library.makeFunction(name: "auroraFragment")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        }
        catch {
            assertionFailure("The aurora's shader does not compile: \(error)")
            return nil
        }
        self.device = device
        self.queue = queue
    }

    func draw(in layer: CAMetalLayer, time: Double, progress: Double) {
        guard let drawable = layer.nextDrawable(), let buffer = queue.makeCommandBuffer() else {
            return
        }
        encode(into: drawable.texture, buffer: buffer, time: time, progress: progress)
        buffer.present(drawable)
        buffer.commit()
    }

    /// The aurora standing still, for where a layer cannot be drawn: a
    /// thumbnail, or a page of a PDF.
    func image(time: Double, progress: Double) -> CGImage? {
        let width = Int(Self.size.width)
        let height = Int(Self.size.height)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer() else {
            return nil
        }
        encode(into: texture, buffer: buffer, time: time, progress: progress)
        buffer.commit()
        buffer.waitUntilCompleted()

        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ),
            let data = context.data
        else {
            return nil
        }
        texture.getBytes(
            data,
            bytesPerRow: width * 4,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )
        return context.makeImage().flatMap(jpeg)
    }

    /// The image as a JPEG, which a PDF keeps as it is: its grain makes the
    /// image many times larger otherwise, on every page.
    private func jpeg(_ image: CGImage) -> CGImage? {
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard
            let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]),
            let provider = CGDataProvider(data: data as CFData)
        else {
            return nil
        }
        return CGImage(
            jpegDataProviderSource: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    private func encode(into texture: MTLTexture, buffer: MTLCommandBuffer, time: Double, progress: Double) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
            return
        }
        var uniforms = Uniforms(
            size: SIMD2(Float(texture.width), Float(texture.height)),
            time: Float(time),
            progress: Float(progress)
        )
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }
}
