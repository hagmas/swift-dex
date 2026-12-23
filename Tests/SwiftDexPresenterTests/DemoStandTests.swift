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
private final class FakeSource: DemoSource {
    let name = "Fake"
    let systemImage = "star"
    var demos: [any Demo] = []
    let problem: String? = nil

    /// What the next look finds.
    var found: [any Demo] = []

    func refresh() async {
        demos = found
    }
}

@MainActor
final class DemoStandTests: XCTestCase {
    func test_choosing_letsGoOfTheDemoBefore() async {
        let stand = DemoStand(sources: [])
        let first = FakeDemo("first")
        let second = FakeDemo("second")

        await stand.choose(first)
        XCTAssertTrue(stand.chosen === first)
        XCTAssertTrue(first.isConnected)

        await stand.choose(second)
        XCTAssertTrue(stand.chosen === second)
        XCTAssertTrue(stand.shown === second)
        XCTAssertFalse(first.isConnected)
        XCTAssertTrue(second.isConnected)
    }

    func test_aDemoThatIsGone_isLetGoOf_butStillDrawn() async {
        let source = FakeSource()
        let stand = DemoStand(sources: [source])
        let demo = FakeDemo("demo")
        source.found = [demo]
        await stand.refresh()
        await stand.choose(demo)

        await stand.refresh()
        XCTAssertTrue(stand.chosen === demo, "kept while it is there")

        source.found = []
        await stand.refresh()
        XCTAssertNil(stand.chosen)
        XCTAssertFalse(demo.isConnected)
        XCTAssertTrue(stand.shown === demo)
    }

    func test_aDemoThatDoesNotConnect_isLetGoOf_andSaysWhy() async {
        let stand = DemoStand(sources: [])
        let demo = FakeDemo("demo")
        demo.failure = CocoaError(.fileNoSuchFile)

        await stand.choose(demo)

        XCTAssertNil(stand.chosen)
        XCTAssertNotNil(stand.problem)
    }

    func test_aDemoThatFailsLate_leavesTheOneChosenSince() async {
        let stand = DemoStand(sources: [])
        let slow = FakeDemo("slow")
        slow.failure = CocoaError(.fileNoSuchFile)
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        slow.gate = Task { for await _ in gate {} }
        let choosing = Task { await stand.choose(slow) }
        while stand.chosen == nil {
            await Task.yield()
        }

        let next = FakeDemo("next")
        await stand.choose(next)
        open.finish()
        await choosing.value

        XCTAssertTrue(stand.chosen === next)
        XCTAssertTrue(next.isConnected)
        XCTAssertNil(stand.problem)
    }

    func test_simulatorsFoundAgain_areTheSameDemos() {
        let source = SimulatorSource()
        let phone = SimulatorDevice(id: "phone", name: "iPhone", runtimeName: "iOS")
        let tablet = SimulatorDevice(id: "tablet", name: "iPad", runtimeName: "iOS", family: .tablet)

        source.found([phone])
        let demo = source.simulators.first
        source.found([tablet, phone])

        XCTAssertEqual(source.simulators.map(\.id), ["tablet", "phone"])
        XCTAssertTrue(source.simulators.last === demo)
        XCTAssertNil(source.problem)

        source.found([])
        XCTAssertTrue(source.demos.isEmpty)
        XCTAssertNotNil(source.problem)
    }
}
