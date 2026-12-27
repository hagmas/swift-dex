import SimulatorBridge
import XCTest

@testable import SwiftDexSimulator

final class SimulatorDeviceTests: XCTestCase {
    func test_turningClockwise_goesRoundTheFourWaysUp() {
        var orientation = SimulatorScreenOrientation.portrait
        var turns: [Int] = []
        for _ in 0..<4 {
            orientation = orientation.turnedClockwise
            turns.append(orientation.quarterTurns)
        }
        XCTAssertEqual(turns, [1, 2, 3, 0])
    }

    func test_howADeviceSaysItIsFolded_isAnAngle() {
        XCTAssertEqual([SimulatorFoldState.closed, .partlyOpen, .flat].map(\.hinge), [0, 135, 180])
    }
}
