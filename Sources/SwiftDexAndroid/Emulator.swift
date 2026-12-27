import Foundation

/// An Android emulator that is running.
struct Emulator: Identifiable, Hashable, Sendable {
    /// What `adb` calls it while it runs, such as "emulator-5554": the next
    /// time, it may be another's.
    let serial: String

    /// The name of its virtual device, the same from one launch to the next.
    let id: String

    /// The version of Android it runs, such as "17".
    let version: String

    /// The name to show, such as "Pixel 10" for "Pixel_10".
    var name: String { id.replacingOccurrences(of: "_", with: " ") }

    /// The emulators that are running, and have started up.
    static func running(_ adb: ADB) throws -> [Emulator] {
        try serials(in: adb.run(["devices"])).compactMap { serial in
            // One that is starting or quitting does not answer.
            let said = try? adb.run(
                ["shell", "getprop sys.boot_completed; getprop ro.boot.qemu.avd_name; getprop ro.build.version.release"],
                on: serial
            )
            return said.flatMap { Emulator(serial: serial, properties: $0) }
        }
    }

    init(serial: String, id: String, version: String) {
        self.serial = serial
        self.id = id
        self.version = version
    }

    /// Reads what an emulator says of itself, or `nil` until it has started
    /// up: whether it has, its virtual device's name and its version, each on
    /// a line.
    init?(serial: String, properties: String) {
        let lines = properties.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.count >= 3, lines[0] == "1" else {
            return nil
        }
        self.init(serial: serial, id: lines[1].isEmpty ? serial : lines[1], version: lines[2])
    }

    /// The serial numbers of the emulators that are ready in what
    /// `adb devices` says.
    static func serials(in devices: String) -> [String] {
        devices.split(whereSeparator: \.isNewline).compactMap { line in
            let words = line.split(whereSeparator: \.isWhitespace)
            guard words.count == 2, words[1] == "device", words[0].hasPrefix("emulator-") else {
                return nil
            }
            return String(words[0])
        }
    }
}
