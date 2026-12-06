@preconcurrency import AVFoundation
import CoreVideo

/// Writes images to a movie at the times they were taken.
///
/// Frames are captured as often as the window can be, which is never quite
/// evenly; each is written at the moment it was taken, so the movie keeps the
/// pace of the slide however unevenly it was caught. Used from one task at a
/// time only.
final class MovieWriter {
    let url: URL
    let width: Int
    let height: Int

    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var last: CMTime?

    /// How many frames were written.
    private(set) var frames = 0

    /// A movie at `url`, `width` by `height` pixels, replacing whatever is
    /// there.
    init(url: URL, width: Int, height: Int, fps: Int) throws {
        self.url = url
        self.width = width
        self.height = height

        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)

        input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    // Generous: slides are mostly flat colour and sharp words,
                    // which a thin stream smears.
                    AVVideoAverageBitRateKey: width * height * 6,
                    AVVideoExpectedSourceFrameRateKey: fps,
                ],
                AVVideoColorPropertiesKey: [
                    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
                ],
            ]
        )
        input.expectsMediaDataInRealTime = true
        adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        writer.startSession(atSourceTime: .zero)
    }

    /// Writes `image`, taken `time` after the movie began, stretched to the
    /// movie's size.
    ///
    /// Passed over if the encoder is still busy with the last.
    func append(_ image: CGImage, at time: Duration) {
        let time = CMTime(seconds: time / .seconds(1), preferredTimescale: 600)
        guard
            input.isReadyForMoreMediaData,
            last.map({ time > $0 }) ?? true,
            let pool = adaptor.pixelBufferPool
        else {
            return
        }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else {
            return
        }

        CVPixelBufferLockBaseAddress(buffer, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )
        context?.interpolationQuality = .high
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        CVPixelBufferUnlockBaseAddress(buffer, [])

        if adaptor.append(buffer, withPresentationTime: time) {
            last = time
            frames += 1
        }
    }

    /// Ends the movie at `end`, so that the last frame is shown until then.
    func finish(at end: Duration) async throws {
        input.markAsFinished()
        let end = CMTime(seconds: end / .seconds(1), preferredTimescale: 600)
        writer.endSession(atSourceTime: max(end, last ?? .zero))
        await writer.finishWriting()
        if writer.status != .completed {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
    }
}
