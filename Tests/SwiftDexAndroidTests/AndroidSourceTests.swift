import XCTest

@testable import SwiftDexAndroid

@MainActor
final class AndroidSourceTests: XCTestCase {
    private let adb = ADB(url: URL(filePath: "/adb"))
    private let pixel = Emulator(serial: "emulator-5554", id: "Pixel_10", version: "17")
    private let other = Emulator(serial: "emulator-5556", id: "Pixel_9", version: "16")

    func test_withoutADB_saysHowToComeByIt_untilItIsThere() {
        let source = AndroidSource()

        source.found([], through: nil)
        XCTAssertEqual(source.missing?.command, "brew install --cask android-platform-tools")

        source.found([], through: adb)
        XCTAssertNil(source.missing)
        XCTAssertEqual(source.problem, "No emulator is running")
    }

    func test_emulatorsFoundAgain_areTheSameDemos() {
        let source = AndroidSource()
        source.found([pixel], through: adb)
        let demo = source.emulators[0]

        source.found([other, pixel], through: adb)

        XCTAssertEqual(source.demos.map(\.id), ["Pixel_9", "Pixel_10"])
        XCTAssertTrue(source.emulators[1] === demo)
        XCTAssertNil(source.problem)
    }

    /// It may be another's serial number the next time, and needs connecting
    /// to again.
    func test_anEmulatorStartedAgain_isAnotherDemo_ofTheSameID() {
        let source = AndroidSource()
        source.found([pixel], through: adb)
        let demo = source.emulators[0]

        source.found([Emulator(serial: "emulator-5558", id: "Pixel_10", version: "17")], through: adb)

        XCTAssertFalse(source.emulators[0] === demo)
        XCTAssertEqual(source.demos.map(\.id), ["Pixel_10"])
    }
}
