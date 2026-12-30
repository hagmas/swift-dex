import SwiftUI

/// Draws a ``SequenceDiagram``.
///
/// ```swift
/// SequenceDiagramView(Checkout())
///     .nodeStyle(.service)
///     .lineStyle(.request)
/// ```
///
/// Its participants are drawn in the ``NodeStyle`` around it, and its messages
/// in the ``LineStyle``, as a figure's nodes and lines are. The lifelines take
/// after the messages, only fainter.
///
/// The participants always show, above the timeline and below it. A timeline
/// there is no room for scrolls between them, fading out where there is more
/// of it, and follows a message added at its end. To have the whole of it
/// drawn regardless, past the room there is, say ``SequenceOverflow/visible``.
///
/// Asked to appear in phases with ``SwiftUICore/View/figureAnimation(_:)``, it
/// makes room for a new message first, and draws the message in once there is.
///
/// Like a ``FigureView``, it takes all the room it is given and draws the
/// diagram at its own size in the middle. Read how big the whole of it is with
/// ``SwiftUICore/View/onFigureSizeChange(_:)``, and draw it into an image with
/// ``FigureRenderer``, which never cuts the timeline.
public struct SequenceDiagramView<Content: SequenceDiagram>: View {
    private let diagram: Content
    private let spacing: CGFloat
    private let rowSpacing: CGFloat
    private let overflow: SequenceOverflow

    @Environment(\.lineStyle) private var lineStyle
    @Environment(\.figureAnimation) private var figureAnimation
    @Environment(\.isInsideFigure) private var isInsideFigure
    @Environment(\.figureIsStill) private var figureIsStill
    @Environment(\.figureSizeAction) private var figureSizeAction
    @Environment(\.figureExtentAction) private var figureExtentAction

    /// How many times the rows have finished making room, which is what
    /// messages appearing in phases wait for — see ``LinePhaseTracker``.
    @State private var finished = 0
    @State private var phaseTracker = LinePhaseTracker()

    /// Draws a diagram.
    ///
    /// - Parameters:
    ///   - diagram: The diagram to draw.
    ///   - spacing: The least space between two participants. They are held
    ///     further apart where the words between them need it.
    ///   - rowSpacing: The space between one message and the next.
    ///   - overflow: What becomes of a timeline there is no room for.
    public init(
        _ diagram: Content,
        spacing: CGFloat = 48,
        rowSpacing: CGFloat = 20,
        overflow: SequenceOverflow = .scroll
    ) {
        self.diagram = diagram
        self.spacing = spacing
        self.rowSpacing = rowSpacing
        self.overflow = overflow
    }

    /// The content and behavior of the view.
    public var body: some View {
        placed
            .modifier(PhasedAppearing(tracker: phaseTracker, finished: $finished))
            // For this diagram alone, as a figure's are.
            .transformPreference(FigureMarksPreference.self) { $0 = FigureMarksPreference.defaultValue }
            .transformPreference(ElementAppearPreference.self) { $0 = ElementAppearPreference.defaultValue }
            .transformPreference(LabelBoundsPreference.self) { $0 = LabelBoundsPreference.defaultValue }
    }

    /// The diagram, in the middle of the room there is.
    @ViewBuilder private var placed: some View {
        if isInsideFigure {
            content
        }
        else {
            content
                // Moved as one: a part that is new goes where the rest of the
                // diagram is as it moves to make room, not where it will end.
                .geometryGroup()
                // The least said too, or a diagram with too little room would
                // be given more, and nothing would ever be cut.
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
    }

    private var content: some View {
        let participants = diagram.participants.uniqued()
        let rows = PlacedRow.rows(of: diagram.timeline, among: participants.map(\.id), in: lineStyle)
        let _ = figureAnimation == nil ? () : phaseTracker.note(rows.map(\.id))

        return SequenceLayout(
            participants: participants.map(\.id),
            rows: rows.map(\.shape),
            spacing: spacing,
            rowSpacing: rowSpacing,
            isCut: overflow == .scroll && !figureIsStill && !isInsideFigure
        ) {
            ForEach(participants, id: \.id) { participant in
                head(participant)
                    .sequencePart(.participant(participant.id))
                    .transition(ElementAppearTransition())
            }
            // The words themselves are drawn with their arrows. These are
            // only for the layout to know their size, and to say where they
            // are while it changes.
            ForEach(rows) { row in
                RowLabel(row: row)
                    .hidden()
                    .sequencePart(.row(row.id))
                    // Unseen, but it says how far making room has come, for
                    // the messages that wait for it.
                    .transition(AsymmetricTransition(insertion: ElementAppearTransition(), removal: IdentityTransition()))
            }
            Color.clear.sequencePart(.viewport)
            Color.clear.sequencePart(.timeline)
            Color.clear
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: { size in
                    guard !isInsideFigure else {
                        return
                    }
                    figureSizeAction?(size)
                    // In the middle of the view, and all there is to draw.
                    figureExtentAction?(
                        CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
                    )
                }
                .sequencePart(.diagram)
        }
        .environment(\.isInsideFigure, true)
        .background {
            ZStack {
                // A lifeline comes with its participant, before any message.
                ForEach(participants.map { Self.lifelineID($0.id) }, id: \.self) { id in
                    LineStandIn(id: id, shown: nil)
                        .transition(LineAppearTransition(id: id, drawsIn: true))
                }
                ForEach(rows) { row in
                    LineStandIn(
                        id: row.id,
                        shown: figureAnimation == nil ? nil : phaseTracker.shows(row.id, finished: finished)
                    )
                    .transition(LineAppearTransition(id: row.id, drawsIn: figureAnimation == nil))
                }
            }
        }
        .overlayPreferenceValue(FigureMarksPreference.self) { marks in
            GeometryReader { proxy in
                let places = marks.sequence.mapValues { proxy[$0] }
                if let viewport = places[.viewport], let whole = places[.timeline] {
                    timeline(participants.map(\.id), rows, places: places, appeared: marks.lines)
                        .frame(width: whole.width, height: whole.height)
                        .modifier(
                            Scrolling(
                                height: whole.height,
                                viewport: viewport.size,
                                fade: lineStyle.labelFontSize * 3,
                                last: rows.last?.id,
                                count: rows.count
                            )
                        )
                        .position(x: viewport.midX, y: viewport.midY)

                    // Hung from the end of the timeline, wherever it is on
                    // its way to.
                    ForEach(participants, id: \.id) { participant in
                        if let above = places[.participant(participant.id)] {
                            Color.clear
                                .frame(width: 0, height: 0)
                                .overlay(alignment: .top) { head(participant).fixedSize() }
                                .position(x: above.midX, y: viewport.maxY)
                        }
                    }
                    .environment(\.isInsideFigure, true)
                }
            }
        }
    }

    private func head(_ participant: any NodeContent) -> AnyView {
        func framed(_ participant: some NodeContent) -> AnyView {
            AnyView(NodeFrame(id: participant.id, content: participant.body))
        }
        return framed(participant)
    }

    /// The lifelines and the messages over them, with the top of the timeline
    /// at the top of the view.
    private func timeline(
        _ participants: [NodeID],
        _ rows: [PlacedRow],
        places: [SequencePart: CGRect],
        appeared: [DrawnLineID: CGFloat]
    ) -> some View {
        let whole = places[.timeline] ?? .zero
        let middles = participants.reduce(into: [NodeID: CGFloat]()) { middles, id in
            middles[id] = places[.participant(id)].map { $0.midX - whole.minX }
        }
        // Drawn again every frame only while something flows, as a figure is.
        let flowing = rows.contains { $0.style.flow != nil }

        return TimelineView(.animation(paused: !flowing || figureIsStill)) { clock in
            let time = flowing && !figureIsStill ? clock.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                ForEach(participants, id: \.self) { id in
                    if let x = middles[id] {
                        let line = Self.lifelineID(id)
                        LineView(
                            route: RoutedLine(
                                id: line,
                                line: 0,
                                points: [CGPoint(x: x, y: 0), CGPoint(x: x, y: whole.height)],
                                arrow: .none
                            ),
                            style: lineStyle.lifeline,
                            appeared: appeared[line] ?? 1
                        )
                        .transition(.identity)
                    }
                }
                ForEach(rows) { row in
                    if let label = places[.row(row.id)], let from = middles[row.message.from], let to = middles[row.message.to] {
                        LineView(
                            route: row.route(
                                from: from,
                                to: to,
                                label: label.offsetBy(dx: -whole.minX, dy: -whole.minY)
                            ),
                            style: row.style,
                            appeared: appeared[row.id] ?? 1,
                            time: time
                        )
                        // Drawn in, which fading would only blur.
                        .transition(.identity)
                    }
                }
            }
        }
    }

    private static func lifelineID(_ id: NodeID) -> DrawnLineID {
        DrawnLineID(key: LineKey(route: [id], name: .id("lifeline")), occurrence: 0)
    }
}

/// What becomes of a sequence diagram's timeline when there is no room for it.
public enum SequenceOverflow: Hashable, Sendable {
    /// It scrolls between the participants, which stay where they are.
    case scroll

    /// All of it is drawn, past the room there is.
    case visible
}

/// A message that is drawn, with what it takes to place and draw it.
struct PlacedRow: Identifiable {
    let id: DrawnLineID
    let message: Message
    let style: LineStyle
    let shape: SequenceLayout.RowShape

    /// The rows of `timeline` between two of `participants`.
    static func rows(of timeline: [TimelineRow], among participants: [NodeID], in lineStyle: LineStyle) -> [PlacedRow] {
        var seen: [LineKey: Int] = [:]
        return timeline.compactMap { row in
            let message =
                switch row.content {
                case .message(let message): message
                }
            guard let from = participants.firstIndex(of: message.from),
                let to = participants.firstIndex(of: message.to)
            else {
                return nil
            }
            // Those a `for` makes are written in one place and may say the
            // same, so which time it is tells two alike apart.
            let key = LineKey(route: [message.from, message.to], name: .label(message.label), place: row.place)
            let id = DrawnLineID(key: key, occurrence: seen[key, default: 0])
            seen[key, default: 0] += 1

            let style = message.style(in: lineStyle)
            let shape = SequenceGeometry.Row(
                from: from,
                to: to,
                label: .zero,
                labelPadding: style.labelPadding,
                clearance: Swift.max(style.arrowHead.size ?? style.width * 5, style.labelPadding) * 1.5,
                loop: CGSize(width: style.labelFontSize * 2, height: style.labelFontSize * 1.5)
            )
            return PlacedRow(id: id, message: message, style: style, shape: .init(id: id, row: shape))
        }
    }

    /// The row's arrow, between two lifelines, given where its words go.
    func route(from: CGFloat, to: CGFloat, label: CGRect) -> RoutedLine {
        let loop = shape.row.loop
        guard message.from != message.to else {
            let out = from + loop.width
            let top = label.midY - loop.height / 2
            return RoutedLine(
                id: id,
                line: 0,
                points: [
                    CGPoint(x: from, y: top),
                    CGPoint(x: out, y: top),
                    CGPoint(x: out, y: top + loop.height),
                    CGPoint(x: from, y: top + loop.height),
                ],
                arrow: .end,
                label: message.label,
                labelPoint: CGPoint(x: out, y: label.midY),
                labelSide: CGVector(dx: 1, dy: 0)
            )
        }
        let y = label.maxY + style.labelPadding
        return RoutedLine(
            id: id,
            line: 0,
            points: [CGPoint(x: from, y: y), CGPoint(x: to, y: y)],
            arrow: .end,
            label: message.label,
            labelPoint: CGPoint(x: (from + to) / 2, y: y),
            labelSide: CGVector(dx: 0, dy: -1)
        )
    }
}

/// A row's words as ``LineView`` sets them, to be measured.
private struct RowLabel: View {
    let row: PlacedRow

    var body: some View {
        if let label = row.message.label {
            Text(label)
                .font(.system(size: row.style.labelFontSize))
                .padding(.horizontal, row.style.labelPadding)
        }
        else {
            Color.clear.frame(width: 0, height: 0)
        }
    }
}

/// Shows as much of a timeline as fits, scrolled, and fading out at an edge
/// there is more past.
///
/// The timeline is not in the scroll view, but drawn beneath an empty one that
/// says how far to move it: `ImageRenderer`, which draws a deck's thumbnails
/// and PDFs, leaves out whatever is in a scroll view.
private struct Scrolling: ViewModifier {
    /// How tall the whole timeline is.
    let height: CGFloat

    let viewport: CGSize

    /// How far in from an edge the fading reaches, at most.
    let fade: CGFloat

    /// The last row, and how many there are.
    let last: DrawnLineID?
    let count: Int

    /// How far down the timeline is scrolled.
    @State private var scrolled: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)

    /// Whether to keep to the end of the timeline as it grows: from when a row
    /// is added there until someone scrolls.
    @State private var isFollowing = false

    func body(content: Content) -> some View {
        // Whatever is left of the last pixel is not worth a scroll view.
        let isCut = height > viewport.height + 0.5
        let below = Swift.max(height - viewport.height - scrolled, 0)

        content
            .offset(y: isCut ? -scrolled : 0)
            .frame(width: viewport.width, height: viewport.height, alignment: .top)
            .mask {
                if isCut {
                    mask(above: scrolled, below: below)
                }
                else {
                    // Nothing to hide, and an arrowhead may reach past.
                    Rectangle().padding(-fade)
                }
            }
            .overlay {
                // There before it is needed, so that a timeline outgrowing
                // its room is followed from the first message that does.
                ScrollView(.vertical) {
                    Color.clear.frame(height: height)
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                .scrollPosition($position)
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting || phase == .tracking {
                        isFollowing = false
                    }
                }
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y + $0.contentInsets.top
                } action: { _, offset in
                    scrolled = offset
                }
                .allowsHitTesting(isCut)
            }
            .onChange(of: Rows(last: last, count: count)) { old, new in
                isFollowing = new.count > old.count && new.last != old.last
                follow(to: height)
            }
            // Every frame, while the timeline grows in an animation.
            .onChange(of: height) { _, height in
                follow(to: height)
            }
    }

    private struct Rows: Equatable {
        let last: DrawnLineID?
        let count: Int
    }

    private func follow(to height: CGFloat) {
        if isFollowing, height > viewport.height {
            position.scrollTo(y: height - viewport.height)
        }
    }

    /// Clear at an edge there is more past, the clearer the more there is.
    private func mask(above: CGFloat, below: CGFloat) -> some View {
        let reach = Swift.min(fade, viewport.height / 3)

        func edge(_ more: CGFloat, from start: UnitPoint, to end: UnitPoint) -> some View {
            let hidden = reach > 0 ? Swift.min(Swift.max(more / reach, 0), 1) : 0
            return LinearGradient(colors: [.black.opacity(1 - hidden), .black], startPoint: start, endPoint: end)
                .frame(height: reach)
        }

        return VStack(spacing: 0) {
            edge(above, from: .top, to: .bottom)
            Rectangle()
            edge(below, from: .bottom, to: .top)
        }
        .padding(.horizontal, -reach)
    }
}

private extension LineStyle {
    /// The lifelines of a diagram whose messages are drawn in this style.
    var lifeline: LineStyle {
        LineStyle(color: color.opacity(0.35), width: width * 0.75, lineCap: lineCap)
    }
}

private extension [any NodeContent] {
    /// The first of each identity: two alike could not be told apart.
    func uniqued() -> [any NodeContent] {
        var seen = Set<NodeID>()
        return filter { seen.insert($0.id).inserted }
    }
}
