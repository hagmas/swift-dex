import SwiftUI
import XCTest

@testable import SwiftDexPresenter

/// Stands for anything shown in a talk.
@Observable
@MainActor
final class FakeDemo: Demo {
    let id: String
    var name: String { id }
    let detail: String? = nil
    let systemImage = "star"

    private(set) var isConnected = false

    /// What connecting fails with, if it does.
    var failure: (any Error)?

    /// Waited for by connecting, before it is done.
    var gate: Task<Void, Never>?

    init(_ id: String) {
        self.id = id
    }

    func connect() async throws {
        isConnected = true
        await gate?.value
        if let failure {
            throw failure
        }
    }

    func disconnect() {
        isConnected = false
    }

    var body: some View { Color.red }

    var controls: some View { EmptyView() }
}

@Observable
@MainActor
final class FakeSource: DemoSource {
    let name = "Fake"
    let systemImage = "star"
    var demos: [any Demo] = []
    let problem: String? = nil

    /// What the next look finds.
    var found: [any Demo] = []

    init(_ demos: [any Demo] = []) {
        self.demos = demos
        found = demos
    }

    func refresh() async {
        demos = found
    }
}

extension DemoStand {
    /// Waits until every demo is connected to, or has failed to be.
    func settle() async {
        for demo in bound {
            await demo.connecting?.value
        }
    }
}

@MainActor
final class DemoStandTests: XCTestCase {
    private let suite = "DemoStandTests"
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func test_binding_takesTheFirstFreeKey_andConnectsEach() async {
        let first = FakeDemo("first")
        let second = FakeDemo("second")
        let source = FakeSource([first, second])
        let stand = DemoStand(sources: [source])

        stand.bind(first, of: source)
        stand.bind(second, of: source)
        await stand.settle()

        XCTAssertEqual(stand.bound.map(\.key), [1, 2])
        XCTAssertEqual(stand.bound.map(\.status), [.connected, .connected])
        XCTAssertTrue(first.isConnected)
        XCTAssertTrue(second.isConnected)
    }

    func test_aDemo_isBoundOnce() {
        let demo = FakeDemo("demo")
        let source = FakeSource([demo])
        let stand = DemoStand(sources: [source])

        stand.bind(demo, of: source)
        stand.bind(demo, of: source)

        XCTAssertEqual(stand.bound.count, 1)
    }

    func test_nothingMoreIsBound_withEveryKeyTaken() {
        let demos = (1...10).map { FakeDemo("\($0)") }
        let source = FakeSource(demos)
        let stand = DemoStand(sources: [source])

        demos.forEach { stand.bind($0, of: source) }

        XCTAssertEqual(stand.bound.map(\.key), Array(1...9))
        XCTAssertTrue(stand.freeKeys.isEmpty)
    }

    func test_moving_takesOnlyAFreeKey_andKeepsTheOrder() {
        let first = FakeDemo("first")
        let second = FakeDemo("second")
        let source = FakeSource([first, second])
        let stand = DemoStand(sources: [source])
        stand.bind(first, of: source)
        stand.bind(second, of: source)

        stand.move(stand.bound[0], to: 2)
        XCTAssertEqual(stand.demo(boundTo: 1)?.demoID, "first")

        stand.move(stand.bound[0], to: 5)
        XCTAssertEqual(stand.bound.map(\.demoID), ["second", "first"])
        XCTAssertEqual(stand.bound.map(\.key), [2, 5])
    }

    func test_unbinding_letsGoOfTheDemo_andFreesItsKey() async {
        let demo = FakeDemo("demo")
        let source = FakeSource([demo])
        let stand = DemoStand(sources: [source])
        stand.bind(demo, of: source)
        await stand.settle()

        stand.unbind(stand.bound[0])

        XCTAssertFalse(demo.isConnected)
        XCTAssertNil(stand.demo(boundTo: 1))
        XCTAssertEqual(stand.freeKeys.first, 1)
    }

    func test_aDemoThatIsGone_keepsItsKey_andIsConnectedToOnceItIsBack() async {
        let demo = FakeDemo("demo")
        let source = FakeSource([demo])
        let stand = DemoStand(sources: [source])
        stand.bind(demo, of: source)
        await stand.settle()

        source.found = []
        await stand.refresh()
        let bound = stand.bound[0]
        XCTAssertEqual(bound.status, .away)
        XCTAssertFalse(bound.isThere)
        XCTAssertFalse(demo.isConnected)
        XCTAssertTrue(bound.demo === demo, "still drawn, if it is shown")

        // A source may make another of it, as a simulator started again is.
        let back = FakeDemo("demo")
        source.found = [back]
        await stand.refresh()
        await stand.settle()
        XCTAssertEqual(bound.status, .connected)
        XCTAssertTrue(bound.demo === back)
        XCTAssertTrue(back.isConnected)
    }

    func test_aDemoThatDoesNotConnect_saysWhy_andIsTriedAgain() async {
        let demo = FakeDemo("demo")
        demo.failure = CocoaError(.fileNoSuchFile)
        let source = FakeSource([demo])
        let stand = DemoStand(sources: [source])
        stand.bind(demo, of: source)
        await stand.settle()

        guard case .failed = stand.bound[0].status else {
            return XCTFail("\(stand.bound[0].status)")
        }
        XCTAssertFalse(stand.bound[0].isThere)

        demo.failure = nil
        await stand.refresh()
        await stand.settle()
        XCTAssertEqual(stand.bound[0].status, .connected)
    }

    func test_aDemoLetGoOfWhileItConnects_staysSo() async {
        let demo = FakeDemo("demo")
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        demo.gate = Task { for await _ in gate {} }
        let source = FakeSource([demo])
        let stand = DemoStand(sources: [source])
        stand.bind(demo, of: source)
        let bound = stand.bound[0]
        let connecting = bound.connecting
        XCTAssertEqual(bound.status, .connecting)

        source.found = []
        await stand.refresh()
        open.finish()
        await connecting?.value

        XCTAssertEqual(bound.status, .away)
    }

    func test_bindings_areKept_forTheNextLaunch() async {
        let first = FakeDemo("first")
        let second = FakeDemo("second")
        let source = FakeSource([first, second])
        let stand = DemoStand(sources: [source], defaults: defaults)
        stand.bind(first, of: source)
        stand.bind(second, of: source)
        stand.move(stand.bound[0], to: 7)

        // Only one of them is there at the next launch.
        let again = FakeDemo("first")
        let next = DemoStand(sources: [FakeSource([again])], defaults: defaults)
        XCTAssertEqual(next.bound.map(\.key), [2, 7])
        XCTAssertEqual(next.bound.map(\.name), ["second", "first"])

        await next.refresh()
        await next.settle()
        XCTAssertEqual(next.bound.map(\.status), [.away, .connected])
        XCTAssertTrue(again.isConnected)
    }

    func test_bindingsOfASourceNotGiven_areLeftOut() {
        let demo = FakeDemo("demo")
        let source = FakeSource([demo])
        DemoStand(sources: [source], defaults: defaults).bind(demo, of: source)

        XCTAssertTrue(DemoStand(sources: [], defaults: defaults).bound.isEmpty)
    }
}
