import XCTest

@testable import SwiftDexSimulator

@MainActor
final class SimulatorSourceTests: XCTestCase {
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
