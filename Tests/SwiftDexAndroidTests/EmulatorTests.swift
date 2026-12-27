import SwiftUI
import XCTest

@testable import SwiftDexAndroid
@testable import SwiftDexDevice

final class EmulatorTests: XCTestCase {
    // MARK: Finding adb

    private let home = URL(filePath: "/Users/me")

    private func adb(environment: [String: String] = [:], at paths: String...) -> String? {
        ADB.find(environment: environment, home: home) { paths.contains($0.path) }?.url.path
    }

    func test_adb_isWhereTheEnvironmentSays_first() {
        XCTAssertEqual(
            adb(
                environment: ["ANDROID_HOME": "/sdk"],
                at: "/opt/homebrew/bin/adb",
                "/Users/me/Library/Android/sdk/platform-tools/adb",
                "/sdk/platform-tools/adb"
            ),
            "/sdk/platform-tools/adb"
        )
    }

    func test_adb_isAndroidStudios_thenHomebrews() {
        let studio = "/Users/me/Library/Android/sdk/platform-tools/adb"

        XCTAssertEqual(adb(at: "/opt/homebrew/bin/adb", studio), studio)
        XCTAssertEqual(adb(environment: ["ANDROID_HOME": ""], at: "/opt/homebrew/bin/adb"), "/opt/homebrew/bin/adb")
        XCTAssertNil(adb())
    }

    // MARK: Finding emulators

    func test_serials_areOfEmulatorsThatAreReady() {
        let said = """
            List of devices attached
            emulator-5554\tdevice
            emulator-5556\toffline
            1A2B3C4D\tdevice
            """

        XCTAssertEqual(Emulator.serials(in: said), ["emulator-5554"])
    }

    func test_anEmulator_isNamedAfterItsVirtualDevice() {
        let emulator = Emulator(serial: "emulator-5554", properties: "1\r\nPixel_10\r\n17")

        XCTAssertEqual(emulator, Emulator(serial: "emulator-5554", id: "Pixel_10", version: "17"))
        XCTAssertEqual(emulator?.name, "Pixel 10")
    }

    func test_anEmulatorStartingUp_isNotThereYet() {
        XCTAssertNil(Emulator(serial: "emulator-5554", properties: "\nPixel_10\n17"))
    }

    // MARK: Shape

    private let display = """
        DisplayDeviceInfo{"Built-in Screen": 1080 x 2424, density 420, 420.0 x 420.0 dpi, cutout DisplayCutout{\
        cutoutPathParserInfo={CutoutPathParserInfo{displayWidth=1080 displayHeight=2424 physicalDisplayWidth=1080 \
        physicalDisplayHeight=2424 density={2.625} cutoutSpec={m 581.5,86.5 a 42,42 0 0 0 -84,0 42,42 0 0 0 84,0 z @left} \
        rotation={0}}}}, roundedCorners RoundedCorners{[RoundedCorner{position=TopLeft, radius=132, center=Point(132, 132)}]}}
        """

    func test_shape_isReadFromTheDisplay() {
        let shape = EmulatorShape(display: display)

        XCTAssertEqual(shape.cornerRadius, 132)
        XCTAssertEqual(shape.density, 2.625)
        XCTAssertEqual(shape.camera, DeviceFrame.Camera(center: CGPoint(x: 539.5, y: 86.5), radius: 42))
    }

    func test_shape_ofACameraMeasuredFromTheMiddle() {
        let shape = EmulatorShape(display: display.replacing("581.5", with: "42").replacing(" @left", with: ""))

        XCTAssertEqual(shape.camera?.center, CGPoint(x: 540, y: 86.5))
    }

    func test_shape_withoutACamera_orAnything() {
        XCTAssertNil(EmulatorShape(display: "cutoutSpec={}").camera)
        XCTAssertEqual(EmulatorShape(display: "").cornerRadius, 0)
    }

    func test_frame_isAPhone_withItsButtonsOnTheRight() {
        let frame = EmulatorShape(display: display).frame(screenSize: CGSize(width: 1080, height: 2424))

        XCTAssertEqual(frame.family, .phone)
        XCTAssertEqual(frame.make, .android)
        XCTAssertEqual(frame.buttons.map(\.edge), [.trailing, .trailing])
    }

    /// The clock starts 14 pixels in, 58 down, on a screen said to be rounded
    /// by 132, which would cut it off.
    func test_frame_leavesTheClockInTheCornerWhole() {
        let frame = EmulatorShape(display: display).frame(screenSize: CGSize(width: 1080, height: 2424))
        let screen = RoundedRectangle(cornerRadius: frame.cornerRadiusFraction * 1080, style: .continuous)
            .path(in: CGRect(x: 0, y: 0, width: 1080, height: 2424))

        XCTAssertTrue(screen.contains(CGPoint(x: 12, y: 58)))
    }

    func test_frame_ofAScreenLessRound_isAsItSays() {
        let shape = EmulatorShape(display: "RoundedCorner{position=TopLeft, radius=54,")

        XCTAssertEqual(
            shape.frame(screenSize: CGSize(width: 1080, height: 2424)).cornerRadiusFraction,
            0.05,
            accuracy: 1e-9
        )
    }

    func test_frame_ofAScreenSaidToBeSquare_isRoundedALittle() {
        var shape = EmulatorShape(display: "")
        shape.density = 2.7

        let frame = shape.frame(screenSize: CGSize(width: 1080, height: 2400))
        XCTAssertEqual(frame.cornerRadiusFraction, 0.05, accuracy: 1e-9)
    }

    func test_frame_ofAWideScreen_isATablet() {
        var shape = EmulatorShape(display: "")
        shape.density = 2

        let frame = shape.frame(screenSize: CGSize(width: 1600, height: 2560))
        XCTAssertEqual(frame.family, .tablet)
        XCTAssertTrue(frame.buttons.isEmpty)
    }

    // MARK: Which way up

    func test_quarterTurns_areTakenFromWhichSideIsUp() {
        // As an emulator says them, turned clockwise each time.
        let said = ["0:9.81:0", "-9.81:-1.90735e-06:0", "-8.57617e-07:-9.81:0", "9.81:-1.90735e-06:0"]

        XCTAssertEqual(
            said.map { EmulatorLink.quarterTurns(acceleration: "acceleration = \($0)\r\nOK") },
            [0, 1, 2, 3]
        )
    }

    func test_quarterTurns_lyingFlat_areNotKnown() {
        XCTAssertNil(EmulatorLink.quarterTurns(acceleration: "acceleration = 0:0.1:9.81"))
        XCTAssertNil(EmulatorLink.quarterTurns(acceleration: "KO: no such sensor"))
    }
}
