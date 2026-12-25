import WebKit
import XCTest

@testable import SwiftDexPresenter

@MainActor
final class WebDemoTests: XCTestCase {
    private func url(_ string: String) throws -> URL {
        try XCTUnwrap(URL(string: string))
    }

    func test_aPage_isToldByItsName_andSaysWhereItIs() throws {
        let docs = WebDemo("Docs", url: try url("https://example.com/docs"))
        XCTAssertEqual(docs.id, "Docs")
        XCTAssertEqual(docs.detail, "example.com")
        XCTAssertEqual(WebDemo("Local", url: try url("http://localhost:3000")).detail, "localhost:3000")
    }

    func test_connecting_loadsThePage_andDisconnectingClosesIt() async throws {
        let demo = WebDemo("Page", url: try url("data:text/html,<title>Hello</title>"))

        try await demo.connect()
        XCTAssertEqual(demo.page?.title, "Hello")

        demo.disconnect()
        XCTAssertNil(demo.page)
    }

    func test_aPageThatCannotBeHad_failsToConnect() async throws {
        // Nothing listens there. (Not a low port: WebKit refuses some of those
        // with an empty page, not an error.)
        let demo = WebDemo("Page", url: try url("http://127.0.0.1:59998"))

        do {
            try await demo.connect()
            XCTFail("connected")
        }
        catch {
            XCTAssertEqual((error as NSError).domain, NSURLErrorDomain)
        }
    }

    func test_aSource_hasThePagesItIsGiven() throws {
        let source: any DemoSource = .web([
            WebDemo("One", url: try url("https://example.com/1")),
            WebDemo("Two", url: try url("https://example.com/2")),
        ])

        XCTAssertEqual(source.demos.map(\.id), ["One", "Two"])
        XCTAssertNil(source.problem)
    }
}
