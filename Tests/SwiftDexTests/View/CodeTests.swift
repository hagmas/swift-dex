import AppKit
import SwiftUI
import XCTest

@testable import SwiftDex

@MainActor
final class CodeTests: XCTestCase {
    func test_aBlankLineIsAsTallAsALineOfCode() {
        let full = height(of: "let a = 1\nlet b = 2\nlet c = 3")
        XCTAssertEqual(height(of: "let a = 1\n\nlet c = 3"), full)
    }

    func test_aLineOfSpacesIsAsTallAsALineOfCode() {
        let full = height(of: "let a = 1\nlet b = 2\nlet c = 3")
        XCTAssertEqual(height(of: "let a = 1\n    \nlet c = 3"), full)
    }

    func test_aBlankLineInsideBracesIsAsTallAsALineOfCode() {
        let full = height(of: "func f() {\n    a()\n    b()\n    c()\n}")
        XCTAssertEqual(height(of: "func f() {\n    a()\n\n    c()\n}"), full)
    }

    func test_marksThatMarkdownReadsAreDrawnAsTheyAre() {
        // In a monospaced font, as many characters are as wide.
        let plain = size(of: "// a xboldx and xcodex")
        XCTAssertEqual(size(of: "// a *bold* and `code`"), plain)
        XCTAssertEqual(size(of: "\"[a](b)\"").width, size(of: "\"xaxxbx\"").width)
    }

    private func height(of code: String) -> CGFloat {
        size(of: code).height
    }

    private func size(of code: String) -> CGSize {
        NSHostingView(rootView: Code(code: code)).fittingSize
    }
}
