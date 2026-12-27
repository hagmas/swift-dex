import SwiftUI

/// The demos a talk can show, each bound to a number key and connected.
///
/// They are bound in the key bindings window, before the talk, and stay so
/// across talks and launches.
@Observable
@MainActor
final class DemoStand {
    /// The keys a demo can be bound to.
    static let keys = 1...9

    /// Where the bindings are kept.
    static let defaultsKey = "SwiftDexDemoKeys"

    /// Where its demos are found.
    let sources: [any DemoSource]

    /// The demos bound to a key, in the order of their keys.
    private(set) var bound: [BoundDemo]

    private let defaults: UserDefaults?

    /// Takes up the demos bound at the last launch.
    ///
    /// - Parameters:
    ///   - sources: Where the demos are found.
    ///   - defaults: Where the bindings are kept, or `nil` not to keep them.
    init(sources: [any DemoSource], defaults: UserDefaults? = nil) {
        self.sources = sources
        self.defaults = defaults
        let saved = defaults?.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([SavedDemo].self, from: $0) }
        bound = (saved ?? [])
            .filter { saved in sources.contains { $0.name == saved.source } }
            .map(BoundDemo.init)
    }

    /// The keys nothing is bound to.
    var freeKeys: [Int] {
        Self.keys.filter { demo(boundTo: $0) == nil }
    }

    /// The demo bound to a key, if one is.
    func demo(boundTo key: Int) -> BoundDemo? {
        bound.first { $0.key == key }
    }

    /// Whether a source's demo is bound to a key.
    func isBound(_ demo: any Demo, of source: any DemoSource) -> Bool {
        bound.contains { $0.source == source.name && $0.demoID == demo.id }
    }

    /// The picture that stands for a bound demo: its source's, whether or not
    /// the demo is there.
    func icon(of demo: BoundDemo) -> Image {
        sources.first { $0.name == demo.source }?.icon ?? Image(systemName: demo.systemImage)
    }

    /// Binds a demo to the first free key, if there is one, and connects to
    /// it.
    func bind(_ demo: any Demo, of source: any DemoSource) {
        guard let key = freeKeys.first, !isBound(demo, of: source) else {
            return
        }
        let new = BoundDemo(
            SavedDemo(
                key: key,
                source: source.name,
                id: demo.id,
                name: demo.name,
                systemImage: demo.systemImage
            )
        )
        bound.append(new)
        keep()
        new.found(demo)
    }

    /// Binds a demo to another key, if it is free.
    func move(_ demo: BoundDemo, to key: Int) {
        guard freeKeys.contains(key) else {
            return
        }
        demo.key = key
        keep()
    }

    /// Frees a demo's key, and lets go of the demo.
    func unbind(_ demo: BoundDemo) {
        demo.letGo()
        bound.removeAll { $0 === demo }
        keep()
    }

    /// Looks again at which demos there are, connecting to those bound to a
    /// key, and letting go of those that are there no more.
    func refresh() async {
        for source in sources {
            await source.refresh()
            for demo in bound where demo.source == source.name {
                demo.found(source.demos.first { $0.id == demo.demoID })
            }
        }
    }

    /// Looks at which demos there are every few seconds, for as long as the
    /// task that calls it runs.
    func watch() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(3))
        }
    }

    /// Puts the bindings in the order of their keys, and keeps them for the
    /// next launch.
    private func keep() {
        bound.sort { $0.key < $1.key }
        defaults?.set(try? JSONEncoder().encode(bound.map(\.saved)), forKey: Self.defaultsKey)
    }
}
