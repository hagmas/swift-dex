import Foundation

/// The Android Debug Bridge, Google's own way for a Mac to talk to an Android
/// device: a command that comes with Android Studio.
///
/// Its calls block, so they are made on `AndroidQueue`.
struct ADB: Sendable {
    /// Where the command is.
    let url: URL

    /// Looks for the command where it is installed: where the environment
    /// says the Android SDK is, where Android Studio puts it, and where
    /// Homebrew does.
    ///
    /// An app opened from the Finder has none of a shell's environment, so
    /// the last two are looked in by name.
    static func find(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        isThere: (URL) -> Bool = { FileManager.default.isExecutableFile(atPath: $0.path) }
    ) -> ADB? {
        let sdks =
            ["ANDROID_HOME", "ANDROID_SDK_ROOT"].compactMap { environment[$0] }
            .filter { !$0.isEmpty }
            .map { URL(filePath: $0) } + [home.appending(path: "Library/Android/sdk")]
        let places =
            sdks.map { $0.appending(path: "platform-tools/adb") }
            + ["/opt/homebrew/bin/adb", "/usr/local/bin/adb"].map { URL(filePath: $0) }
        return places.first(where: isThere).map(ADB.init)
    }

    /// Runs the command for the device with the given serial number, or for
    /// none, and returns what it says.
    ///
    /// One that takes longer than a few seconds, as when a device does not
    /// answer, is given up.
    @discardableResult
    func run(_ arguments: [String], on serial: String? = nil) throws -> String {
        let process = process(arguments, on: serial)
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let givingUp = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: givingUp)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        givingUp.cancel()
        let said = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else {
            throw AndroidError(said.isEmpty ? "The device did not answer." : said)
        }
        return said
    }

    /// The command for a device, not running yet.
    func process(_ arguments: [String], on serial: String?) -> Process {
        let process = Process()
        process.executableURL = url
        process.arguments = (serial.map { ["-s", $0] } ?? []) + arguments
        process.standardInput = FileHandle.nullDevice
        return process
    }
}

/// Why something asked of an emulator could not be done.
struct AndroidError: LocalizedError {
    let errorDescription: String?

    init(_ description: String) {
        errorDescription = description
    }
}

/// The queue emulators are looked for and talked to on, as `adb` is waited
/// for: some milliseconds each time, and longer if it was not running.
enum AndroidQueue {
    private static let queue = DispatchQueue(label: "SwiftDexAndroid")

    static func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: work())
            }
        }
    }
}
