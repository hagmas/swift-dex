import Combine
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

/// A row of a geometry, and how big its words are.
private enum Sized {
    case message(Int, Int, width: CGFloat = 0)
    case phase([Sized], title: CGFloat = 0, isCollapsed: Bool = false)
}

private func id(_ place: Int...) -> DrawnLineID {
    id(place)
}

private func id(_ place: [Int]) -> DrawnLineID {
    DrawnLineID(key: LineKey(route: [], name: .label(nil), place: place.map(LineKey.Step.index)), occurrence: 0)
}

/// The geometry of rows whose words are 10 high, each known by its index, in
/// a phase after the phase's.
private func geometry(_ rows: [Sized], columns: Int = 3) -> SequenceGeometry {
    var sizes: [DrawnLineID: CGSize] = [:]

    func shapes(_ rows: [Sized], in place: [Int]) -> [SequenceGeometry.Row] {
        rows.enumerated().map { index, row in
            let place = place + [index]
            switch row {
            case .message(let from, let to, let width):
                sizes[id(place)] = CGSize(width: width, height: 10)
                let loop = CGSize(width: 20, height: 30)
                return .message(id(place), .init(from: from, to: to, labelPadding: 4, clearance: 5, loop: loop))
            case .phase(let rows, let title, let isCollapsed):
                sizes[id(place)] = CGSize(width: title, height: 10)
                let box = SequenceGeometry.Box(
                    rows: shapes(rows, in: place),
                    isCollapsed: isCollapsed,
                    padding: EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4),
                    titleSpacing: 5,
                    titleAlignment: .leading
                )
                return .phase(id(place), box)
            }
        }
    }

    let shapes = shapes(rows, in: [])
    let participants = Array(repeating: CGSize(width: 40, height: 20), count: columns)
    return SequenceGeometry(participants: participants, rows: shapes, sizes: sizes, spacing: 10, rowSpacing: 8)
}

final class SequenceGeometryTests: XCTestCase {
    func testColumnsStandApartByTheSpacing() {
        XCTAssertEqual(geometry([]).columns, [20, 70, 120])
    }

    func testWordsHoldTheirColumnsApartWhicheverWayTheyGo() {
        XCTAssertEqual(geometry([.message(0, 1, width: 90)]).columns, [20, 120, 170])
        XCTAssertEqual(geometry([.message(1, 0, width: 90)]).columns, [20, 120, 170])
    }

    func testWordsAcrossSeveralColumnsUseTheRoomThereIs() {
        XCTAssertEqual(geometry([.message(0, 2, width: 60)]).columns, [20, 70, 120])
        XCTAssertEqual(geometry([.message(0, 2, width: 200)]).columns, [20, 70, 230])
    }

    func testALoopHoldsTheNextColumnOff() {
        XCTAssertEqual(geometry([.message(0, 0, width: 60)]).columns, [20, 109, 159])
    }

    func testALoopOnTheLastColumnWidensTheDiagram() {
        XCTAssertEqual(geometry([]).width, 140)
        XCTAssertEqual(geometry([.message(2, 2, width: 60)]).width, 120 + 20 + 4 + 60)
    }

    func testRowsFollowOneAnotherDown() {
        let geometry = geometry([.message(0, 1), .message(1, 1), .message(1, 0)])
        // A loop is as tall as it comes back down, with its words in its middle.
        XCTAssertEqual((0..<3).map { geometry.words[id($0)]?.minY }, [8, 40, 68])
        XCTAssertEqual(geometry.timelineHeight, 98)
        XCTAssertEqual(geometry.participantHeight, 20)
    }

    func testAPhaseIsBoxedAroundItsRows() {
        let geometry = geometry([.phase([.message(0, 1)]), .message(0, 1)])
        // Its title 1 in from the top, its message 5 below that, and 3 left.
        XCTAssertEqual(geometry.boxes, [id(0): CGRect(x: 18, y: 8, width: 56, height: 33)])
        XCTAssertEqual(geometry.words[id(0)]?.origin, CGPoint(x: 20, y: 9))
        XCTAssertEqual(geometry.words[id(0, 0)]?.minY, 24)
        XCTAssertEqual(geometry.words[id(1)]?.minY, 49)
    }

    func testACollapsedPhaseIsItsTitleAndAsWideAsItWas() {
        func rows(isCollapsed: Bool) -> [Sized] {
            [.phase([.message(0, 1, width: 90), .phase([.message(1, 1, width: 60)])], isCollapsed: isCollapsed)]
        }
        let expanded = geometry(rows(isCollapsed: false))
        let collapsed = geometry(rows(isCollapsed: true))
        XCTAssertEqual(collapsed.columns, expanded.columns)
        XCTAssertEqual(collapsed.width, expanded.width)
        XCTAssertEqual(collapsed.boxes[id(0)]?.width, expanded.boxes[id(0)]?.width)
        XCTAssertEqual(collapsed.boxes[id(0)]?.height, 12)
        XCTAssertEqual(collapsed.boxes.count, 1)
        XCTAssertEqual(collapsed.words.count, 1)
        XCTAssertEqual(expanded.words.count, 4)
    }

    func testBoxesInsideOneAnotherStayInsideTheDiagram() throws {
        var rows: [Sized] = [.message(0, 2)]
        for _ in 0..<15 {
            rows = [.phase(rows)]
        }
        let geometry = geometry(rows)
        let outer = try XCTUnwrap(geometry.boxes[id(0)])
        XCTAssertEqual(outer.minX, 0)
        XCTAssertEqual(outer.maxX, geometry.width)
        XCTAssertGreaterThan(geometry.width, 140)
    }

    func testABoxStaysClearOfWhoHasNoPartInIt() throws {
        let geometry = geometry([.phase([.message(0, 0, width: 60)], title: 200)])
        let box = try XCTUnwrap(geometry.boxes[id(0)])
        XCTAssertEqual(box.width, 206)
        XCTAssertEqual(geometry.columns[1], box.maxX + 2.5)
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
        ResolvedRow.rows(of: timeline(), among: [.a, .b], in: .standard).all.map(\.id)
    }

    func testAPhaseWithNothingDrawnInItIsLeftOut() {
        let rows = ids {
            Phase("Empty") {}
            Phase("Elsewhere") {
                Phase("Inside") {
                    Message(from: .a, to: .c)
                }
            }
        }
        XCTAssertEqual(rows, [])
    }

    func testAPhaseStaysTheSameAsItsTitleChangesAndItExpands() {
        func timeline(_ title: String, isCollapsed: Bool) -> [DrawnLineID] {
            ids {
                Phase(title, isCollapsed: isCollapsed) {
                    Message(from: .a, to: .b)
                }
            }
        }
        XCTAssertEqual(timeline("Payment", isCollapsed: true), timeline("Paid", isCollapsed: false))
    }

    func testAPhaseChangesTheDiagramsStyleForItselfAlone() throws {
        @TimelineBuilder var timeline: [TimelineRow] {
            Phase("Outer") {
                Phase("Inner") {
                    Message(from: .a, to: .b)
                }
            }
            .clusterStyle { $0.titleSize = 30 }
            .clusterStyle {
                $0.titleSize = 10
                $0.dash = [5, 5]
            }
        }
        let diagram = ClusterStyle.standard.with { $0.cornerRadius = 3 }
        let phases = ResolvedRow.rows(of: timeline, among: [.a, .b], in: .standard, diagram).all.phases
        XCTAssertEqual(phases.map(\.style.cornerRadius), [3, 3])
        XCTAssertEqual(phases.map(\.style.titleSize), [30, ClusterStyle.standard.titleSize])
        XCTAssertEqual(phases.map(\.style.dash), [[5, 5], []])
    }

    func testAPhaseReplacesTheDiagramsStyleForItselfAlone() {
        @TimelineBuilder var timeline: [TimelineRow] {
            Phase("Outer") {
                Phase("Inner") {
                    Message(from: .a, to: .b)
                }
            }
            .clusterStyle(ClusterStyle(titleSize: 30))
        }
        let diagram = ClusterStyle.standard.with { $0.cornerRadius = 3 }
        let phases = ResolvedRow.rows(of: timeline, among: [.a, .b], in: .standard, diagram).all.phases
        XCTAssertEqual(phases.map(\.style.cornerRadius), [ClusterStyle.standard.cornerRadius, 3])
        XCTAssertEqual(phases.map(\.style.titleSize), [30, ClusterStyle.standard.titleSize])
    }

    func testPhasesThatHoldTheSameAreToldApart() {
        func timeline(_ titles: [String]) -> [DrawnLineID] {
            ids {
                for title in titles {
                    Phase(title) {
                        Message(from: .a, to: .b, "again")
                    }
                }
                Phase("last") {
                    Message(from: .a, to: .b, "again")
                }
            }
        }
        let rows = timeline(["one", "two", "two"])
        XCTAssertEqual(Set(rows).count, 8)
        // One added ahead in a loop leaves the others as they were.
        XCTAssertEqual(Array(timeline(["new", "one", "two", "two"]).dropFirst(2)), rows)
    }

    func testWhatIsInACollapsedPhaseIsHidden() {
        @TimelineBuilder var timeline: [TimelineRow] {
            Phase("Expanded") {
                Message(from: .a, to: .b, "visible")
                Phase("Collapsed", isCollapsed: true) {
                    Phase("Inside") {
                        Message(from: .a, to: .b, "hidden")
                    }
                }
            }
        }
        let rows = ResolvedRow.rows(of: timeline, among: [.a, .b], in: .standard).all
        let visible = rows.filter { !$0.isHidden }
        XCTAssertEqual(visible.messages.map(\.message.label), ["visible"])
        XCTAssertEqual(visible.phases.map(\.phase.name), ["Expanded", "Collapsed"])
        XCTAssertEqual(rows.count, 5)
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

    func testAParticipantHasAStyleOfItsOwnAboveAndBelow() throws {
        struct Two: SequenceDiagram {
            var participants: [any NodeContent] {
                TextNode(.a, title: "")
                TextNode(.b, title: "").nodeStyle { $0.fill = .red }
            }

            var timeline: [TimelineRow] {
                Message(from: .a, to: .b)
            }
        }

        let view = SequenceDiagramView(Two(), spacing: 0, participants: .aboveAndBelow)
            .nodeStyle(NodeStyle(fill: .blue, minWidth: 100))
            .fixedSize()
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        XCTAssertEqual(bitmap.pixelsWide, 200)
        for y in [10, bitmap.pixelsHigh - 10] {
            let a = try XCTUnwrap(bitmap.colorAt(x: 50, y: y))
            let b = try XCTUnwrap(bitmap.colorAt(x: 150, y: y))
            XCTAssertGreaterThan(a.blueComponent, a.redComponent, "\(y)")
            XCTAssertGreaterThan(b.redComponent, b.blueComponent, "\(y)")
        }
    }

    func testMessagesThereFromTheStartWaitForNothing() throws {
        let plain = SequenceDiagramView(Talk(messages: 3))
        let one = try XCTUnwrap(FigureRenderer(content: plain).pngData())
        let other = try XCTUnwrap(FigureRenderer(content: plain.figureAnimation(.phased)).pngData())
        XCTAssertEqual(one, other)
    }

    func testParticipantsShowBelowOnlyWhenAskedTo() throws {
        let above = try size(of: SequenceDiagramView(Talk()))
        let both = try size(of: SequenceDiagramView(Talk(), participants: .aboveAndBelow))
        XCTAssertEqual(above.width, both.width)
        // By as tall as a participant is, words and the space around them.
        XCTAssertGreaterThan(both.height, above.height + 20)
    }

    func testAPhaseFadesWithEverythingInIt() throws {
        struct Nested: SequenceDiagram {
            var outer = 1.0
            var inner = 1.0

            var participants: [any NodeContent] {
                TextNode(.a, title: "a")
                TextNode(.b, title: "b")
            }

            var timeline: [TimelineRow] {
                Phase("") {
                    Phase("") {
                        Message(from: .a, to: .b) { $0.color = .red }
                    }
                    .opacity(inner)
                }
                .opacity(outer)
            }
        }

        /// How red the reddest of the picture is, which only the message is.
        func red(_ diagram: Nested) throws -> CGFloat {
            let view = SequenceDiagramView(diagram)
                .nodeStyle(NodeStyle(fill: .black, stroke: .black))
                .clusterStyle(ClusterStyle(fill: .black, stroke: .black))
                .background(.black)
            let image = NSBitmapImageRep(cgImage: try XCTUnwrap(FigureRenderer(content: view).cgImage))
            var most: CGFloat = 0
            for x in 0..<image.pixelsWide {
                for y in 0..<image.pixelsHigh {
                    if let color = image.colorAt(x: x, y: y) {
                        most = Swift.max(most, color.redComponent - color.blueComponent)
                    }
                }
            }
            return most
        }

        let whole = try red(Nested())
        XCTAssertGreaterThan(whole, 0.5)
        XCTAssertEqual(try red(Nested(outer: 0)), 0, accuracy: 0.02)
        XCTAssertEqual(try red(Nested(inner: 0)), 0, accuracy: 0.02)
        let half = try red(Nested(outer: 0.5))
        XCTAssertLessThan(half, whole * 0.8)
        XCTAssertLessThan(try red(Nested(outer: 0.5, inner: 0.5)), half * 0.8)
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
        // `ImageRenderer` would leave out what is in a scroll view.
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

    /// What the diagram in the window says of its timeline.
    private var probe = TimelineProbe()

    /// A window of a diagram, which a new probe is told of.
    private func window(of diagram: some View, height: CGFloat = 300) -> NSWindow {
        probe = TimelineProbe()
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 300, height: height),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: diagram.environment(\.timelineProbe, probe))
        window.orderBack(nil)
        return window
    }

    private func scrollByHand(_ distance: CGFloat) async throws {
        probe.scroll(distance)
        try await Task.sleep(for: .milliseconds(100))
    }

    func testItStaysWhereItIsAsAMessageIsAdded() async throws {
        let model = Model()
        let window = window(of: Host(model: model))
        defer { window.close() }

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(probe.offset, 0, accuracy: 1)
        let height = probe.height
        XCTAssertGreaterThan(height, 300)

        model.messages += 1
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertGreaterThan(probe.height, height)
        XCTAssertEqual(probe.offset, 0, accuracy: 1)
    }

    @Observable
    final class Clicks {
        var isCollapsed = true
    }

    private struct Boxed: SequenceDiagram {
        let isCollapsed: Bool
        let toggle: @MainActor @Sendable () -> Void

        var participants: [any NodeContent] {
            TextNode(.a, title: "a")
            TextNode(.b, title: "b")
        }

        var timeline: [TimelineRow] {
            Phase(isCollapsed: isCollapsed) {
                Message(from: .a, to: .b, "inside")
            } title: {
                Button("Phase", action: toggle).buttonStyle(.plain)
            }
            for _ in 0..<30 {
                Message(from: .a, to: .b, "again")
            }
        }
    }

    private struct BoxedHost: View {
        let clicks: Clicks

        var body: some View {
            SequenceDiagramView(Boxed(isCollapsed: clicks.isCollapsed) { clicks.isCollapsed.toggle() })
                .frame(width: 300, height: 300)
        }
    }

    func testATitleIsClickedInATimelineThatScrollsUntilItIsScrolledAway() async throws {
        let clicks = Clicks()
        let window = window(of: BoxedHost(clicks: clicks))
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))

        /// Clicks down the whole of the window where the title is, a few
        /// points at a time, until the phase is expanded or collapsed.
        func clickDown() async throws -> Bool {
            let before = clicks.isCollapsed
            for x in stride(from: 60.0, to: 240, by: 15) {
                for y in stride(from: 4.0, to: 300, by: 8) {
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        let event = NSEvent.mouseEvent(
                            with: type,
                            location: CGPoint(x: x, y: y),
                            modifierFlags: [],
                            timestamp: ProcessInfo.processInfo.systemUptime,
                            windowNumber: window.windowNumber,
                            context: nil,
                            eventNumber: 0,
                            clickCount: 1,
                            pressure: 1
                        )
                        window.sendEvent(try XCTUnwrap(event))
                    }
                    await Task.yield()
                    if clicks.isCollapsed != before {
                        return true
                    }
                }
            }
            return false
        }

        let expanded = try await clickDown()
        XCTAssertTrue(expanded)

        try await scrollByHand(60)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(probe.offset, 60, accuracy: 1)
        let collapsed = try await clickDown()
        XCTAssertFalse(collapsed)
    }

    @Observable
    final class Expanding {
        var isCollapsed = true
    }

    /// A phase with messages before it and after it.
    private struct Between: SequenceDiagram {
        let isCollapsed: Bool
        let before: Int
        let after: Int

        var participants: [any NodeContent] {
            TextNode(.a, title: "a")
            TextNode(.b, title: "b")
        }

        var timeline: [TimelineRow] {
            for _ in 0..<before {
                Message(from: .a, to: .b, "before")
            }
            Phase("Phase", isCollapsed: isCollapsed) {
                Message(from: .a, to: .b, "inside")
            }
            for _ in 0..<after {
                Message(from: .a, to: .b, "after")
            }
        }
    }

    private struct BetweenHost: View {
        let model: Expanding
        let before: Int
        let after: Int

        var body: some View {
            SequenceDiagramView(Between(isCollapsed: model.isCollapsed, before: before, after: after))
                .frame(width: 300, height: 300)
        }
    }

    func testItStaysWhereItIsAsAPhaseExpandsAndCollapses() async throws {
        let model = Expanding()
        let window = window(of: BetweenHost(model: model, before: 20, after: 20))
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        try await scrollByHand(100)

        for isCollapsed in [false, true] {
            probe.offsets = []
            withAnimation(.smooth(duration: 0.3)) {
                model.isCollapsed = isCollapsed
            }
            try await Task.sleep(for: .milliseconds(900))
            XCTAssertFalse(probe.offsets.isEmpty)
            XCTAssertTrue(probe.offsets.allSatisfy { abs($0 - 100) < 0.5 }, "\(probe.offsets)")
        }
    }

    @Observable
    final class Opening {
        var open = 0
    }

    /// Phases one after another, one of them expanded and scrolled to at a time.
    private struct Several: SequenceDiagram {
        let open: Int

        var participants: [any NodeContent] {
            TextNode(.a, title: "a")
            TextNode(.b, title: "b")
        }

        var timeline: [TimelineRow] {
            for phase in 1...3 {
                for _ in 0..<8 {
                    Message(from: .a, to: .b, "between")
                }
                Phase("Phase", isCollapsed: phase != open) {
                    Message(from: .a, to: .b, "inside")
                }
                .id(phase)
            }
        }

        var scrollTarget: TimelineTarget? {
            TimelineTarget(open)
        }
    }

    private struct SeveralHost: View {
        let model: Opening

        var body: some View {
            SequenceDiagramView(Several(open: model.open)).frame(width: 300, height: 300)
        }
    }

    /// On its way to a phase further down it only ever goes down: not there at
    /// once, back again, and only then on its way.
    func testItMovesToAPhaseWithoutJumpingThereFirst() async throws {
        let model = Opening()
        let window = window(of: SeveralHost(model: model))
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))

        probe.offsets = []

        for phase in 1...3 {
            withAnimation(.smooth(duration: 0.3)) {
                model.open = phase
            }
            // Until the last move has settled, to the last of its decimals.
            try await Task.sleep(for: .milliseconds(1500))
        }
        // A scroll view wavers by some points on its way; from one phase to the
        // next is some hundreds.
        let offsets = probe.offsets
        let back = zip(offsets, offsets.dropFirst()).filter { $1 < $0 - 1 }
        XCTAssertTrue(back.isEmpty, "went back: \(back)")
        XCTAssertGreaterThan(try XCTUnwrap(offsets.last), 1000)
    }

    @Observable
    final class Targeting {
        var target: Int?
        var anchor = UnitPoint.center
        var collapsed: Set<Int> = []
        init(_ target: Int? = nil) {
            self.target = target
        }
    }

    /// Nine phases as tall as one another, the fifth in the middle.
    private struct Nine: SequenceDiagram {
        let target: Int?
        var anchor = UnitPoint.center
        var collapsed: Set<Int> = []

        var participants: [any NodeContent] {
            TextNode(.a, title: "a")
            TextNode(.b, title: "b")
        }

        var timeline: [TimelineRow] {
            for phase in 1...9 {
                Phase("Phase", isCollapsed: collapsed.contains(phase)) {
                    Message(from: .a, to: .b, "inside").id("inside \(phase)")
                }
                .id(phase)
            }
        }

        var scrollTarget: TimelineTarget? {
            target.map { TimelineTarget($0, anchor: anchor) }
        }
    }

    private struct NineHost: View {
        let model: Targeting

        var body: some View {
            SequenceDiagramView(Nine(target: model.target, anchor: model.anchor, collapsed: model.collapsed))
                .frame(width: 300, height: 400)
        }
    }

    /// Draws the nine phases in a window, and says what shows of them: the
    /// middle of it, as a part of the whole timeline.
    private func withTarget(
        _ target: Int?,
        _ check: @MainActor (Targeting, @MainActor () async throws -> CGFloat) async throws -> Void
    ) async throws {
        let model = Targeting(target)
        let window = window(of: NineHost(model: model), height: 400)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        try await check(model) {
            try await Task.sleep(for: .milliseconds(900))
            return (self.probe.offset + self.probe.viewport / 2) / self.probe.height
        }
    }

    func testItScrollsForItsTargetToBeInTheMiddle() async throws {
        try await withTarget(nil) { model, middle in
            XCTAssertEqual(probe.offset, 0, accuracy: 1)
            model.target = 5
            var now = try await middle()
            XCTAssertEqual(now, 0.5, accuracy: 0.02)
            model.target = 6
            now = try await middle()
            XCTAssertEqual(now, 5.5 / 9, accuracy: 0.02)
            // Past the top, for the first to get there too.
            model.target = 1
            now = try await middle()
            XCTAssertEqual(now, 0.5 / 9, accuracy: 0.03)
            XCTAssertLessThan(probe.offset, -20)
            // It stays where it is without one, or for one that is not there.
            model.target = 5
            _ = try await middle()
            for none in [nil, 10] {
                model.target = none
                now = try await middle()
                XCTAssertEqual(now, 0.5, accuracy: 0.02)
            }
        }
    }

    func testItsTargetGoesWhereItIsAnchored() async throws {
        try await withTarget(nil) { model, middle in
            let probe = self.probe
            @MainActor
            func shown(_ target: Int, _ anchor: UnitPoint) async throws -> ClosedRange<CGFloat> {
                model.target = target
                model.anchor = anchor
                _ = try await middle()
                return (probe.offset / probe.height)...((probe.offset + probe.viewport) / probe.height)
            }
            // A little of what is around it shows too, where it fades.
            let top = try await shown(4, .top)
            XCTAssertEqual(top.lowerBound, 3.0 / 9, accuracy: 0.06)
            XCTAssertLessThan(top.lowerBound, 3.0 / 9)
            let bottom = try await shown(7, .bottom)
            XCTAssertEqual(bottom.upperBound, 7.0 / 9, accuracy: 0.06)
            XCTAssertGreaterThan(bottom.upperBound, 7.0 / 9)
            // Nothing fades at the ends, and no more than them shows.
            let first = try await shown(1, .top)
            XCTAssertEqual(first.lowerBound, 0, accuracy: 0.001)
            let last = try await shown(9, .bottom)
            XCTAssertEqual(last.upperBound, 1, accuracy: 0.001)
        }
    }

    func testItsTargetIsInTheMiddleFromTheStart() async throws {
        try await withTarget(5) { _, middle in
            let now = try await middle()
            XCTAssertEqual(now, 0.5, accuracy: 0.02)
        }
    }

    /// Whichever comes first, expanding a phase or scrolling to it.
    func testAPhaseThatExpandsIsWhereItWouldBeHadItBeenExpanded() async throws {
        try await withTarget(nil) { model, middle in
            model.target = 6
            _ = try await middle()
            let expected = self.probe.offset

            let orders: [[@MainActor () -> Void]] = [
                [{ (model.target, model.collapsed) = (6, []) }],
                [{ model.target = 6 }, { model.collapsed = [] }],
                [{ model.collapsed = [] }, { model.target = 6 }],
            ]
            for order in orders {
                model.target = 2
                model.collapsed = [6]
                _ = try await middle()
                for change in order {
                    change()
                    _ = try await middle()
                }
                XCTAssertEqual(self.probe.offset, expected, accuracy: 0.5)
            }
        }
    }

    func testAMessageIsScrolledToUnlessItIsInACollapsedPhase() throws {
        struct Inside: SequenceDiagram {
            let collapsed: Set<Int>
            let nine = Nine(target: nil)
            var participants: [any NodeContent] { nine.participants }
            var timeline: [TimelineRow] { Nine(target: nil, collapsed: collapsed).timeline }
            var scrollTarget: TimelineTarget? { TimelineTarget("inside 7") }
        }
        func picture(_ diagram: some SequenceDiagram) throws -> Data {
            let renderer = ImageRenderer(content: SequenceDiagramView(diagram).frame(width: 300, height: 400))
            return try XCTUnwrap(NSBitmapImageRep(cgImage: XCTUnwrap(renderer.cgImage)).representation(using: .png, properties: [:]))
        }
        XCTAssertNotEqual(try picture(Inside(collapsed: [])), try picture(Nine(target: nil)))
        XCTAssertEqual(try picture(Inside(collapsed: [7])), try picture(Nine(target: nil, collapsed: [7])))
    }

    func testAStillPictureIsOfItsTarget() throws {
        func picture(_ target: Int?) throws -> Data {
            let renderer = ImageRenderer(
                content: SequenceDiagramView(Nine(target: target)).frame(width: 300, height: 400)
            )
            return try XCTUnwrap(NSBitmapImageRep(cgImage: XCTUnwrap(renderer.cgImage)).representation(using: .png, properties: [:]))
        }
        XCTAssertNotEqual(try picture(nil), try picture(1))
        XCTAssertNotEqual(try picture(nil), try picture(5))
    }

    func testScrollingIsTakenOnlyOverATimelineThatScrolls() throws {
        let hand = ScrollingHand()
        var distances: [CGFloat] = []
        hand.scroll = { distances.append($0) }
        hand.isEnabled = true
        // Drawn at half its size, a point of the screen is two of its own.
        hand.height = 200
        hand.drawnHeight = 100
        hand.listen()
        defer { hand.stop() }

        func scroll(down: Int32, across: Int32 = 0) throws {
            let event = try XCTUnwrap(
                CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -down, wheel2: across, wheel3: 0)
            )
            event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            NSApplication.shared.sendEvent(try XCTUnwrap(NSEvent(cgEvent: event)))
        }

        try scroll(down: 6)
        XCTAssertEqual(distances, [])
        hand.isOver = true
        try scroll(down: 6)
        try scroll(down: -4)
        XCTAssertEqual(distances, [12, -8])
        try scroll(down: 1, across: 9)
        hand.isEnabled = false
        try scroll(down: 6)
        XCTAssertEqual(distances, [12, -8])
    }

    func testItIsMovedByHandFromEndToEndAndStaysThere() async throws {
        try await withTarget(nil) { model, middle in
            try await self.scrollByHand(50)
            try await self.scrollByHand(30)
            XCTAssertEqual(self.probe.offset, 80, accuracy: 0.5)
            try await self.scrollByHand(-5000)
            XCTAssertEqual(self.probe.offset, 0, accuracy: 0.5)
            try await self.scrollByHand(5000)
            XCTAssertEqual(self.probe.offset, self.probe.height - self.probe.viewport, accuracy: 0.5)
            // Until there is another target.
            model.target = 5
            _ = try await middle()
            try await self.scrollByHand(-40)
            let held = self.probe.offset
            model.collapsed = [9]
            _ = try await middle()
            XCTAssertEqual(self.probe.offset, held, accuracy: 0.5)
            model.target = 6
            _ = try await middle()
            XCTAssertGreaterThan(self.probe.offset, held + 40)
        }
    }

    func testTheLastPhaseGetsToTheMiddlePastTheEnd() async throws {
        try await withTarget(nil) { model, middle in
            let end = self.probe.height - self.probe.viewport
            model.target = 9
            let now = try await middle()
            XCTAssertEqual(now, 8.5 / 9, accuracy: 0.03)
            XCTAssertGreaterThan(self.probe.offset, end + 20)
            // By hand from there, without a leap back to the end.
            let past = self.probe.offset
            try await self.scrollByHand(-10)
            XCTAssertEqual(self.probe.offset, past - 10, accuracy: 0.5)
        }
    }

    func testTakenHoldOfOnItsWayItStaysInTheHand() async throws {
        try await withTarget(9) { model, _ in
            withAnimation(.smooth(duration: 0.6)) {
                model.target = 2
            }
            try await Task.sleep(for: .milliseconds(150))
            let held = self.probe.offset
            self.probe.offsets = []
            try await self.scrollByHand(5)
            try await Task.sleep(for: .milliseconds(500))
            XCTAssertEqual(self.probe.offset, held, accuracy: 60)
            let moves = self.probe.offsets
            // Were it still moving, or to leap, it would be by hundreds.
            XCTAssertLessThan((moves.max() ?? 0) - (moves.min() ?? 0), 60)
        }
    }

    func testItStaysAtItsTargetOnceThereIsNone() async throws {
        try await withTarget(5) { model, middle in
            model.target = nil
            let now = try await middle()
            XCTAssertEqual(now, 0.5, accuracy: 0.02)
        }
    }

    func testItMovesInTheAnimationItsTargetIsChangedIn() async throws {
        try await withTarget(2) { model, _ in
            let start = self.probe.offset
            withAnimation(.linear(duration: 2)) {
                model.target = 8
            }
            try await Task.sleep(for: .milliseconds(700))
            let partway = self.probe.offset - start
            try await Task.sleep(for: .milliseconds(1800))
            let whole = self.probe.offset - start
            XCTAssertGreaterThan(whole, 300)
            XCTAssertGreaterThan(partway, whole * 0.05)
            XCTAssertLessThan(partway, whole * 0.8)
        }
    }

    func testItIsNoFurtherThanWhatIsLeftOnceAPhaseCollapses() async throws {
        let model = Expanding()
        model.isCollapsed = false
        let window = window(of: BetweenHost(model: model, before: 20, after: 0))
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        try await scrollByHand(5000)
        let before = probe.height
        model.isCollapsed = true
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertLessThan(probe.height, before)
        // There is nowhere further down to go.
        let offset = probe.offset
        try await scrollByHand(5000)
        XCTAssertEqual(probe.offset, offset, accuracy: 0.5)
    }
}
