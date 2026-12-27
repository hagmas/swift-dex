import CoreVideo
import Foundation

/// An emulator's screen as video, and its touch screen, through scrcpy's
/// server running in it.
///
/// The server is a file sent to the device and run there by `adb`. It takes
/// two connections, through a tunnel of `adb`'s: it sends the video on the
/// first, and takes touches on the second. It ends when they close.
final class ScrcpyConnection: Sendable {
    /// The version of the server that comes with this module, which it will
    /// not run without being told.
    static let version = "5.2"

    /// The server, as scrcpy's own release has it.
    static var server: URL? {
        Bundle.module.url(forResource: "scrcpy-server", withExtension: nil, subdirectory: "scrcpy")
    }

    private let video: FileHandle
    private let control: FileHandle
    private let process: Process

    private let sending = DispatchQueue(label: "SwiftDexAndroid.control")

    /// Starts the server in an emulator, and connects to it.
    ///
    /// It takes some tenths of a second, and blocks.
    init(to emulator: Emulator, through adb: ADB) throws {
        guard let server = Self.server else {
            throw AndroidError("scrcpy's server is not in the app.")
        }
        let serial = emulator.serial
        let path = "/data/local/tmp/swiftdex-scrcpy-server.jar"
        try adb.run(["push", server.path, path], on: serial)
        // Told from any other scrcpy running in the device.
        let id = String(format: "%08x", UInt32.random(in: 1...0x7fff_ffff))
        let said = try adb.run(["forward", "tcp:0", "localabstract:scrcpy_\(id)"], on: serial)
        guard let port = UInt16(said) else {
            throw AndroidError(said)
        }
        // What is connected stays so without it.
        defer { _ = try? adb.run(["forward", "--remove", "tcp:\(port)"], on: serial) }

        let options = [
            "scid=\(id)",
            "log_level=warn",
            "tunnel_forward=true",
            "audio=false",
            "send_device_meta=false",
            "video_codec=h264",
            "video_bit_rate=16000000",
            // The picture stays upright on the device however it is turned,
            // with the interface drawn turned in it.
            "capture_orientation=@0",
            "stay_awake=true",
        ]
        process = adb.process(
            ["shell", "CLASSPATH=\(path)", "app_process", "/", "com.genymobile.scrcpy.Server", Self.version] + options,
            on: serial
        )
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()

        // The tunnel takes connections before the server does, and closes
        // them: the server is there once it has sent a byte.
        var connected: FileHandle?
        for _ in 0..<100 where connected == nil && process.isRunning {
            if let socket = Self.connect(to: port), (try? socket.read(upToCount: 1))?.count == 1 {
                connected = socket
            }
            else {
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
        guard let connected, let control = Self.connect(to: port) else {
            process.terminate()
            throw AndroidError("scrcpy's server did not start in the emulator.")
        }
        video = connected
        self.control = control
    }

    /// Reads the video until it ends, on a thread of its own.
    ///
    /// - Parameters:
    ///   - picture: Called with each picture as it comes, on that thread.
    ///   - ended: Called once, when there will be no more.
    func start(
        picture: @escaping @Sendable (CVPixelBuffer) -> Void,
        ended: @escaping @Sendable () -> Void
    ) {
        Thread.detachNewThread { [self] in
            // Nothing the server says there is wanted, but it is not to wait
            // for it to be read.
            let control = control
            Thread.detachNewThread {
                while let said = try? control.read(upToCount: 4096), !said.isEmpty {}
            }
            try? readVideo(picture)
            ended()
        }
    }

    /// Sends the server a message, after those before it.
    func send(_ message: Data) {
        sending.async { [control] in
            try? control.write(contentsOf: message)
        }
    }

    /// Lets go of the emulator: its server ends by itself.
    func stop() {
        for socket in [video, control] {
            // Wakes whoever is reading it, as closing it would not.
            shutdown(socket.fileDescriptor, SHUT_RDWR)
        }
    }

    private func readVideo(_ picture: (CVPixelBuffer) -> Void) throws {
        let decoder = VideoDecoder()
        // What the video is encoded as, which was asked for.
        _ = try read(4)
        while true {
            guard case .video(let count, let isConfiguration) = try ScrcpyMessages.Header(read(ScrcpyMessages.Header.length))
            else {
                // The pictures say their size themselves.
                continue
            }
            let data = try read(count)
            if isConfiguration {
                try decoder.configure(data)
            }
            else if let decoded = autoreleasepool(invoking: { decoder.picture(in: data) }) {
                picture(decoded)
            }
        }
    }

    /// Exactly so many bytes of the video.
    private func read(_ count: Int) throws -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(count)
        while bytes.count < count {
            guard let more = try video.read(upToCount: count - bytes.count), !more.isEmpty else {
                throw AndroidError("The emulator has gone.")
            }
            bytes.append(contentsOf: more)
        }
        return bytes
    }

    /// Connects to a port on this Mac.
    private static func connect(to port: UInt16) -> FileHandle? {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else {
            return nil
        }
        // A touch is sent at once, not held to go with the next, and writing
        // to one that has closed is an error, not the end of the app.
        var yes: Int32 = 1
        setsockopt(descriptor, IPPROTO_TCP, TCP_NODELAY, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        let socket = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        return result == 0 ? socket : nil
    }
}
