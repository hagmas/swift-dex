import CoreMedia
import Foundation
import VideoToolbox

/// Turns H.264, as an Android device encodes its screen, into pictures that a
/// layer can show.
///
/// It is used from one thread.
final class VideoDecoder {
    private var format: CMVideoFormatDescription?
    private var session: VTDecompressionSession?

    deinit {
        if let session {
            VTDecompressionSessionInvalidate(session)
        }
    }

    /// Takes in how what follows is to be decoded, which the device says at
    /// the start, and whenever its screen changes size.
    func configure(_ data: [UInt8]) throws {
        // The two parts of it a decoder wants, told by their types.
        let units = Self.units(in: data)
        guard let sequence = units.first(where: { $0.first.map { $0 & 31 } == 7 }),
            let picture = units.first(where: { $0.first.map { $0 & 31 } == 8 })
        else {
            throw AndroidError("The emulator's video could not be read.")
        }
        var format: CMVideoFormatDescription?
        sequence.withUnsafeBufferPointer { sequence in
            picture.withUnsafeBufferPointer { picture in
                guard let first = sequence.baseAddress, let second = picture.baseAddress else {
                    return
                }
                _ = CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: nil,
                    parameterSetCount: 2,
                    parameterSetPointers: [first, second],
                    parameterSetSizes: [sequence.count, picture.count],
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &format
                )
            }
        }
        if let session {
            VTDecompressionSessionInvalidate(session)
        }
        session = nil
        self.format = format
        guard let format else {
            throw AndroidError("The emulator's video could not be read.")
        }
        VTDecompressionSessionCreate(
            allocator: nil,
            formatDescription: format,
            decoderSpecification: nil,
            // On a surface, which a layer shows as it is.
            imageBufferAttributes: [
                kCVPixelBufferIOSurfacePropertiesKey: [:],
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            ] as CFDictionary,
            outputCallback: nil,
            decompressionSessionOut: &session
        )
        guard let session else {
            throw AndroidError("The emulator's video could not be decoded.")
        }
        VTSessionSetProperty(session, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
    }

    /// The picture in one packet of video, or `nil` if there is none.
    func picture(in data: [UInt8]) -> CVPixelBuffer? {
        guard let session, let sample = sample(of: data) else {
            return nil
        }
        // Decoded before it returns, as it is not asked to do otherwise.
        nonisolated(unsafe) var picture: CVPixelBuffer?
        VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) {
            status,
            _,
            image,
            _,
            _ in
            picture = status == noErr ? image : nil
        }
        return picture
    }

    /// The packet as the decoder takes it: each of its units after its
    /// length, where the device puts a mark between them.
    private func sample(of data: [UInt8]) -> CMSampleBuffer? {
        var bytes = Data(capacity: data.count + 16)
        for unit in Self.units(in: data) {
            withUnsafeBytes(of: UInt32(unit.count).bigEndian) { bytes.append(contentsOf: $0) }
            bytes.append(contentsOf: unit)
        }
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil,
            memoryBlock: nil,
            blockLength: bytes.count,
            blockAllocator: nil,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: bytes.count,
            flags: kCMBlockBufferAssureMemoryNowFlag,
            blockBufferOut: &block
        )
        guard let block, !bytes.isEmpty else {
            return nil
        }
        bytes.withUnsafeBytes { source in
            if let start = source.baseAddress {
                _ = CMBlockBufferReplaceDataBytes(
                    with: start,
                    blockBuffer: block,
                    offsetIntoDestination: 0,
                    dataLength: source.count
                )
            }
        }
        var size = bytes.count
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReady(
            allocator: nil,
            dataBuffer: block,
            formatDescription: format,
            sampleCount: 1,
            sampleTimingEntryCount: 0,
            sampleTimingArray: nil,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &size,
            sampleBufferOut: &sample
        )
        return sample
    }

    /// The units of H.264 in a packet, which stand after a mark of two or
    /// three zeros and a one.
    static func units(in data: [UInt8]) -> [ArraySlice<UInt8>] {
        var marks: [Range<Int>] = []
        var index = 0
        while index + 2 < data.count {
            if data[index] == 0, data[index + 1] == 0, data[index + 2] == 1 {
                let start = index > 0 && data[index - 1] == 0 ? index - 1 : index
                marks.append(start..<index + 3)
                index += 3
            }
            else {
                index += 1
            }
        }
        return marks.indices.map { mark in
            let end = mark + 1 < marks.count ? marks[mark + 1].lowerBound : data.count
            return data[marks[mark].upperBound..<end]
        }
    }
}
