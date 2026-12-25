import SwiftUI

/// A demo a number key is bound to, connected for as long as it is there.
///
/// It outlasts the demo itself: a simulator that is shut down leaves its key
/// bound, and is connected to again once it is back.
@Observable
@MainActor
final class BoundDemo: Identifiable {
    /// How the demo is.
    enum Status: Equatable {
        /// Not found, such as a simulator that is not running.
        case away
        case connecting
        case connected

        /// It is there, but could not be connected to, for the reason given.
        /// It is tried again at every look.
        case failed(String)
    }

    /// The key it is shown with, from 1 to 9.
    var key: Int

    /// The name of the source it is found by.
    let source: String

    /// What the source tells it by.
    let demoID: String

    /// The symbol that stands for it on a button.
    let systemImage: String

    private(set) var status = Status.away

    /// The demo, once it has been found.
    ///
    /// One that has gone is still drawn, and says itself that it is gone.
    private(set) var demo: (any Demo)?

    /// The connecting going on, if any.
    private(set) var connecting: Task<Void, Never>?

    /// What it was called when its key was bound.
    private let boundName: String

    init(_ saved: SavedDemo) {
        key = saved.key
        source = saved.source
        demoID = saved.id
        boundName = saved.name
        systemImage = saved.systemImage
    }

    nonisolated var id: String { "\(source)/\(demoID)" }

    /// What the presenter knows it by, whether or not it is there.
    var name: String { demo?.name ?? boundName }

    /// The key it is shown with, as SwiftUI has it.
    var keyEquivalent: KeyEquivalent {
        KeyEquivalent(Character("\(key)"))
    }

    /// Whether there is something to show.
    var isThere: Bool {
        status == .connected || status == .connecting
    }

    /// Takes what the last look found it to be, and connects to it, or lets
    /// go of it if it is there no more.
    func found(_ found: (any Demo)?) {
        guard let found else {
            letGo()
            return
        }
        if demo !== found {
            letGo()
            demo = found
        }
        connect()
    }

    /// Disconnects from the demo, if it is connected.
    func letGo() {
        guard status != .away else {
            return
        }
        connecting?.cancel()
        connecting = nil
        status = .away
        demo?.disconnect()
    }

    private func connect() {
        guard let demo, connecting == nil, status != .connected else {
            return
        }
        // One that failed says so until it no longer does.
        if status == .away {
            status = .connecting
        }
        connecting = Task {
            let outcome: Status
            do {
                try await demo.connect()
                outcome = .connected
            }
            catch {
                outcome = .failed(error.localizedDescription)
            }
            // It may have been let go of meanwhile.
            guard !Task.isCancelled else {
                return
            }
            connecting = nil
            status = outcome
        }
    }

    var saved: SavedDemo {
        SavedDemo(key: key, source: source, id: demoID, name: name, systemImage: systemImage)
    }
}

/// A bound demo as it is kept from one launch to the next.
struct SavedDemo: Codable {
    let key: Int
    let source: String
    let id: String
    let name: String
    let systemImage: String
}
