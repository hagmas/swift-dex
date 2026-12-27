import CoreGraphics
import Foundation

/// What is said to and by scrcpy's server, in the version that comes with
/// this module.
///
/// scrcpy keeps how it talks to itself, and may change it from one version to
/// the next: a new server is a reason to read this again beside its
/// `doc/develop.md`.
enum ScrcpyMessages {
    /// What the server says before each part of the video.
    enum Header: Equatable {
        /// The pictures from here on are of this size.
        case size(CGSize)

        /// So many bytes of video follow: how to decode it, if
        /// `isConfiguration`, or else a picture.
        case video(bytes: Int, isConfiguration: Bool)

        /// How long a header is.
        static let length = 12

        init(_ bytes: [UInt8]) {
            func number(at index: Int) -> Int {
                bytes[index..<index + 4].reduce(0) { $0 << 8 | Int($1) }
            }
            if bytes[0] & 0x80 != 0 {
                self = .size(CGSize(width: number(at: 4), height: number(at: 8)))
            }
            else {
                self = .video(bytes: number(at: 8), isConfiguration: bytes[0] & 0x40 != 0)
            }
        }
    }

    /// What a finger does, as Android numbers it.
    enum TouchAction: UInt8 {
        case down = 0
        case up = 1
        case move = 2
    }

    /// A key, as Android numbers it.
    enum Key: UInt32 {
        case home = 3
        case back = 4
    }

    /// One moment of a finger, at a point on the screen given as fractions of
    /// its size, which is the size the server last said.
    static func touch(_ action: TouchAction, at location: CGPoint, screenSize size: CGSize) -> Data {
        var message = Data([2, action.rawValue])
        // A finger, not a mouse.
        message.append(bigEndian: UInt64(bitPattern: -2))
        // The last pixel is one short of the size.
        message.append(bigEndian: Int32(min(location.x * size.width, size.width - 1)))
        message.append(bigEndian: Int32(min(location.y * size.height, size.height - 1)))
        message.append(bigEndian: UInt16(size.width))
        message.append(bigEndian: UInt16(size.height))
        message.append(bigEndian: UInt16(action == .up ? 0 : UInt16.max))
        // No mouse buttons.
        message.append(bigEndian: UInt32(0))
        message.append(bigEndian: UInt32(0))
        return message
    }

    /// A key pressed and let go of.
    static func press(_ key: Key) -> Data {
        [UInt8(0), 1].reduce(into: Data()) { message, action in
            message.append(contentsOf: [0, action])
            message.append(bigEndian: key.rawValue)
            // Not repeated, and with no other key held.
            message.append(bigEndian: UInt32(0))
            message.append(bigEndian: UInt32(0))
        }
    }
}

extension Data {
    fileprivate mutating func append(bigEndian number: some FixedWidthInteger) {
        Swift.withUnsafeBytes(of: number.bigEndian) { append(contentsOf: $0) }
    }
}
