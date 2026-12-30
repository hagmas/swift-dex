import SwiftUI
import XCTest

@testable import Loom

private extension NodeID {
    static let a = NodeID("a")
    static let b = NodeID("b")
    static let c = NodeID("c")
}

private struct Talk: SequenceDiagram {
    var messages = 1
    var ids: [NodeID] = [.a, .b]

    var participants: [any NodeContent] {
        for id in ids {
            TextNode(id, title: id.rawValue)
        }
    }

    var timeline: [TimelineRow] {
        for _ in 0..<messages {
            Message(from: .a, to: .b, "again")
        }
    }
}

private func row(_ from: Int, _ to: Int, width: CGFloat = 0) -> (shape: SequenceGeometry.Row, label: CGSize) {
    let shape = SequenceGeometry.Row(
        from: from,
        to: to,
        labelPadding: 4,
        clearance: 5,
        loop: CGSize(width: 20, height: 30)
    )
    return (shape, CGSize(width: width, height: 10))
}

private func geometry(_ rows: [(shape: SequenceGeometry.Row, label: CGSize)], columns: Int = 3) -> SequenceGeometry {
    let sizes = Array(repeating: CGSize(width: 40, height: 20), count: columns)
    return SequenceGeometry(
        participants: sizes,
        rows: rows.map(\.shape),
        labelSizes: rows.map(\.label),
        spacing: 10,
        rowSpacing: 8
    )
}

final class SequenceGeometryTests: XCTestCase {
    func testColumnsStandApartByTheSpacing() {
        XCTAssertEqual(geometry([]).columns, [20, 70, 120])
    }

    func testWordsHoldTheirColumnsApartWhicheverWayTheyGo() {
        XCTAssertEqual(geometry([row(0, 1, width: 90)]).columns, [20, 120, 170])
        XCTAssertEqual(geometry([row(1, 0, width: 90)]).columns, [20, 120, 170])
    }

    func testWordsAcrossSeveralColumnsUseTheRoomThereIs() {
        XCTAssertEqual(geometry([row(0, 2, width: 60)]).columns, [20, 70, 120])
        XCTAssertEqual(geometry([row(0, 2, width: 200)]).columns, [20, 70, 230])
    }

    func testALoopHoldsTheNextColumnOff() {
        XCTAssertEqual(geometry([row(0, 0, width: 60)]).columns, [20, 109, 159])
    }

    func testALoopOnTheLastColumnWidensTheDiagram() {
        XCTAssertEqual(geometry([]).width, 140)
        XCTAssertEqual(geometry([row(2, 2, width: 60)]).width, 120 + 20 + 4 + 60)
    }

    func testRowsFollowOneAnotherDown() {
        let geometry = geometry([row(0, 1), row(1, 1), row(1, 0)])
        // A loop is as tall as it comes back down, with its words in its middle.
        XCTAssertEqual(geometry.labels.map(\.minY), [8, 40, 68])
        XCTAssertEqual(geometry.timelineHeight, 98)
        XCTAssertEqual(geometry.height, 138)
    }
}

@MainActor
final class SequenceDiagramTests: XCTestCase {
    private func size(of view: some View) throws -> CGSize {
        let image = try XCTUnwrap(FigureRenderer(content: view).cgImage)
        return CGSize(width: image.width, height: image.height)
    }

    func testARowToSomeoneWhoIsNotThereIsLeftOut() {
        let rows = ResolvedRow.rows(of: Talk(messages: 2).timeline, among: [.a, .c], in: .standard)
        XCTAssertTrue(rows.isEmpty)
    }

    func testRowsThatSayTheSameAreToldApart() {
        let rows = ResolvedRow.rows(of: Talk(messages: 3).timeline, among: [.a, .b], in: .standard)
        XCTAssertEqual(Set(rows.map(\.id)).count, 3)
    }

    func testARowSentToASideGoesToTheParticipant() {
        let message = Message(from: .a.bottom, to: .b.top)
        XCTAssertEqual([message.from, message.to], [.a, .b])
    }

    func testAMessageChangesTheDiagramsStyleOrReplacesIt() {
        var diagram = LineStyle.standard
        diagram.width = 7

        let plain = Message(from: .a, to: .b).style(in: diagram)
        XCTAssertEqual(plain.width, 7)
        XCTAssertEqual(plain.dash, [])

        let changed = Message(from: .a, to: .b, restyle: { $0.dash = [5, 5] }).style(in: diagram)
        XCTAssertEqual(changed.width, 7)
        XCTAssertEqual(changed.dash, [5, 5])

        let replaced = Message(from: .a, to: .b, style: .standard).style(in: diagram)
        XCTAssertEqual(replaced.width, LineStyle.standard.width)
    }

    private func ids(@TimelineBuilder _ timeline: () -> [TimelineRow]) -> [DrawnLineID] {
        ResolvedRow.rows(of: timeline(), among: [.a, .b], in: .standard).map(\.id)
    }

    func testTheSameMessageInAnotherBranchIsAnother() {
        func timeline(_ step: Int) -> [DrawnLineID] {
            ids {
                Message(from: .a, to: .b, "again")
                if step == 0 {
                    Message(from: .a, to: .b, "again")
                }
                else if step == 1 {
                    Message(from: .a, to: .b, "again")
                }
            }
        }
        XCTAssertEqual(timeline(0), timeline(0))
        XCTAssertEqual(timeline(0)[0], timeline(1)[0])
        XCTAssertNotEqual(timeline(0)[1], timeline(1)[1])
        XCTAssertEqual(timeline(2), [timeline(0)[0]])
    }

    func testAMessageAddedAheadOfOneThatSaysTheSameIsTheNewOne() {
        func timeline(_ step: Int) -> [DrawnLineID] {
            ids {
                if step > 0 {
                    Message(from: .a, to: .b, "again")
                }
                Message(from: .a, to: .b, "again")
            }
        }
        XCTAssertEqual(timeline(1).last, timeline(0).last)
    }

    func testTheSameRowsTwiceInOneArrayAreToldApart() {
        let ask = Talk(messages: 2).timeline
        XCTAssertEqual(Set(ids { ask + ask }).count, 4)
    }

    func testAMessageAddedAheadInALoopLeavesTheOthersAsTheyWere() {
        func timeline(_ labels: [String]) -> [DrawnLineID] {
            ids {
                for label in labels {
                    Message(from: .a, to: .b, label)
                }
            }
        }
        XCTAssertEqual(Array(timeline(["new", "one", "two"]).dropFirst()), timeline(["one", "two"]))
    }

    func testIssues() {
        XCTAssertEqual(Talk().issues(), [])
        XCTAssertEqual(Talk(ids: [.a, .a]).issues(), [.duplicateNodeID(.a)])
        XCTAssertEqual(Talk(ids: [.a.top]).issues(), [.nodeNamedWithASide(.a.top)])
    }

    func testTheImageHoldsTheWholeTimeline() throws {
        let short = try size(of: SequenceDiagramView(Talk(messages: 1)))
        let long = try size(of: SequenceDiagramView(Talk(messages: 100)))
        XCTAssertEqual(short.width, long.width)
        XCTAssertGreaterThan(long.height, short.height + 99 * 20)
    }

    func testMessagesThereFromTheStartWaitForNothing() throws {
        let plain = SequenceDiagramView(Talk(messages: 3))
        let one = try XCTUnwrap(FigureRenderer(content: plain).pngData())
        let other = try XCTUnwrap(FigureRenderer(content: plain.figureAnimation(.phased)).pngData())
        XCTAssertEqual(one, other)
    }

    /// Whether anything is drawn at a height, in an image of a talk with no
    /// room for all of it.
    private func isDrawn(at y: Int, overflow: SequenceOverflow) throws -> Bool {
        let renderer = ImageRenderer(
            content: SequenceDiagramView(Talk(messages: 40), overflow: overflow)
                .frame(width: 300, height: 300)
                .padding(100)
        )
        let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        return (0..<image.pixelsWide).contains { (image.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0 }
    }

    func testOnlyAVisibleTimelineIsDrawnPastItsRoom() throws {
        XCTAssertFalse(try isDrawn(at: 50, overflow: .scroll))
        XCTAssertTrue(try isDrawn(at: 50, overflow: .visible))
    }

    func testATimelineThatScrollsIsDrawnIntoAnImage() throws {
        // `ImageRenderer` leaves out what is in a scroll view.
        XCTAssertTrue(try isDrawn(at: 250, overflow: .scroll))
    }
}

/// A talk that can be told to go on, in a window of its own.
@MainActor
final class SequenceScrollingTests: XCTestCase {
    @Observable
    final class Model {
        var messages = 30
    }

    private struct Host: View {
        let model: Model

        var body: some View {
            SequenceDiagramView(Talk(messages: model.messages)).frame(width: 300, height: 300)
        }
    }

    private func scrollView(in view: NSView) -> NSScrollView? {
        view as? NSScrollView ?? view.subviews.lazy.compactMap { self.scrollView(in: $0) }.first
    }

    func testItStartsAtTheStartAndFollowsWhatIsAdded() async throws {
        let model = Model()
        let host = NSHostingView(rootView: Host(model: model))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 300, height: 300),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }

        try await Task.sleep(for: .milliseconds(300))
        let scroll = try XCTUnwrap(scrollView(in: host))
        XCTAssertEqual(scroll.documentVisibleRect.minY, 0, accuracy: 1)
        // What is under the pointer there is what scrolls.
        XCTAssertNotNil(host.hitTest(CGPoint(x: 150, y: 150))?.enclosingScrollView)

        model.messages += 1
        try await Task.sleep(for: .milliseconds(300))
        let height = try XCTUnwrap(scroll.documentView).frame.height
        XCTAssertGreaterThan(height, 300)
        XCTAssertEqual(scroll.documentVisibleRect.maxY, height, accuracy: 1)
    }
}
