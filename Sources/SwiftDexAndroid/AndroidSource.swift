import Foundation
import SwiftDexDevice
import SwiftDexPresenter
import SwiftUI

extension DemoSource where Self == AndroidSource {
    /// The Android emulators that are running on this Mac.
    public static var android: AndroidSource { AndroidSource() }
}

/// The Android emulators that are running on this Mac, each a demo to show in
/// a talk.
///
/// ```swift
/// DeckScenes(deck: MyDeck(), demos: [.android])
/// ```
///
/// It needs `adb`, which comes with Android Studio. Without it, the key
/// bindings window says how to come by it.
@Observable
@MainActor
public final class AndroidSource: DemoSource {
    /// What the menu they are added from calls them.
    public let name = "Android"

    /// The symbol that stands for them in that menu.
    public let systemImage = "smartphone"

    /// The Android robot, which is not among the system's symbols.
    public var icon: Image { AndroidMark.image }

    /// The emulators that are running, as last looked at.
    private(set) var emulators: [AndroidDemo] = []

    /// Why the last look found none, if it did not.
    public private(set) var problem: String?

    /// `adb`, while it is not on this Mac.
    public private(set) var missing: DemoRequirement?

    /// The emulators that are running, as demos.
    public var demos: [any Demo] { emulators }

    /// Knows of no emulator until it is asked to look.
    public init() {}

    /// Looks again at which emulators are running.
    public func refresh() async {
        let looked = await AndroidQueue.run { () -> Result<(ADB, [Emulator]), any Error>? in
            ADB.find().map { adb in
                Result { (adb, try Emulator.running(adb)) }
            }
        }
        switch looked {
        case nil:
            found([], through: nil)
        case .success(let (adb, running)):
            found(running, through: adb)
            for emulator in emulators {
                await emulator.refresh()
            }
        case .failure(let error):
            // The one in use may well be running still.
            emulators.removeAll { !$0.isInUse }
            problem = error.localizedDescription
        }
    }

    /// Takes the emulators found running, keeping those known already, or
    /// none if there is no `adb` to find them with.
    func found(_ running: [Emulator], through adb: ADB?) {
        let now = running.compactMap { emulator in
            emulators.first { $0.emulator == emulator } ?? adb.map { AndroidDemo(emulator, through: $0) }
        }
        // Seen to change only when it does.
        if now.count != emulators.count || !zip(now, emulators).allSatisfy({ $0 === $1 }) {
            emulators = now
        }
        let missing = adb == nil ? (Self.isSandboxed ? Self.needsNoSandbox : Self.needsADB) : nil
        if self.missing != missing {
            self.missing = missing
        }
        problem = running.isEmpty ? "No emulator is running" : nil
    }

    /// Whether the app is in App Sandbox, where it can neither see nor run
    /// `adb`, there or not.
    private static let isSandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil

    /// How to let the app run `adb`.
    static let needsNoSandbox = DemoRequirement(
        title: "Android needs an app without App Sandbox",
        explanation: "In Xcode, remove App Sandbox from the app under Signing & Capabilities: an app in it cannot run adb."
    )

    /// How to come by `adb`.
    static let needsADB = DemoRequirement(
        title: "Android needs adb",
        explanation: "It comes with Android Studio. Or install it with Homebrew:",
        command: "brew install --cask android-platform-tools"
    )
}

/// An emulator that is running, shown in a talk in the device drawn around
/// it.
///
/// What is done with it while it is connected is `ConnectedEmulator`'s.
@Observable
@MainActor
final class AndroidDemo: Demo {
    let emulator: Emulator

    /// The emulator while it is connected, once it is.
    private(set) var connected: ConnectedEmulator?

    /// Whether the connection ended by itself and could not be made again
    /// yet.
    private var isLost = false

    /// The connecting going on, if any, told from one given up before it.
    private var connecting: UUID?

    @ObservationIgnored private let adb: ADB

    init(_ emulator: Emulator, through adb: ADB) {
        self.emulator = emulator
        self.adb = adb
    }

    var id: String { emulator.id }

    var name: String { emulator.name }

    var detail: String? { "Android \(emulator.version)" }

    let systemImage = "smartphone"

    /// Whether it is connected, or being connected to.
    var isInUse: Bool {
        connected != nil || connecting != nil || isLost
    }

    func connect() async throws {
        disconnect()
        let connecting = UUID()
        self.connecting = connecting
        let made = await AndroidQueue.run { [emulator, adb] in
            Result { try EmulatorLink(to: emulator, through: adb) }
        }
        // It may have been let go of while it was connecting.
        guard self.connecting == connecting else {
            if case .success(let link) = made {
                link.connection.stop()
            }
            return
        }
        self.connecting = nil
        connected = ConnectedEmulator(emulator, link: try made.get())
    }

    func disconnect() {
        connecting = nil
        isLost = false
        connected?.stop()
        connected = nil
    }

    /// Looks again at how the emulator is, while it is connected.
    func refresh() async {
        if connected?.isEnded ?? isLost {
            // The emulator runs still, or it would not have been found.
            do {
                try await connect()
            }
            catch {
                // Tried again at the next look.
                isLost = true
            }
        }
        else {
            await connected?.readPose()
        }
    }

    var body: some View {
        DeviceView(connected, isConnecting: isInUse, kind: "emulator", make: .android)
            // Made again for another connection, since its layers are its
            // emulator's for good.
            .id(connected.map(ObjectIdentifier.init))
    }

    var controls: some View {
        DeviceControls(connected, kind: "emulator")
    }
}
