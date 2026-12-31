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
    @Environment(\.clusterStyle) private var clusterStyle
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
        let rows = ResolvedRow.rows(of: diagram.timeline, among: participants.map(\.id), in: lineStyle, clusterStyle)
        let visible = rows.visible
        let messages = visible.messages
        let phases = visible.phases
        let all = rows.all
        let _ = figureAnimation == nil ? () : phaseTracker.note(messages.map(\.id))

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
            ForEach(visible) { row in
                RowWords(row: row)
                    .hidden()
                    .sequencePart(.row(row.id))
                    // Unseen, but it says how far making room has come, for
                    // the messages that wait for it.
                    .transition(AsymmetricTransition(insertion: ElementAppearTransition(), removal: IdentityTransition()))
            }
            // Measured still, for the participants to stay where they are as
            // a phase expands.
            ForEach(rows.hidden) { row in
                RowWords(row: row)
                    .hidden()
                    .layoutValue(key: SequencePartKey.self, value: .hidden(row.id))
                    .transition(.identity)
            }
            ForEach(phases) { phase in
                Color.clear
                    .sequencePart(.box(phase.id))
                    .transition(.identity)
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
                // So does a phase, which says how much of its box shows.
                ForEach(phases) { phase in
                    LineStandIn(id: phase.id, shown: nil)
                        .transition(LineAppearTransition(id: phase.id, drawsIn: true))
                }
                ForEach(messages) { row in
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
                    timeline(participants.map(\.id), messages, phases, places: places, appeared: marks.lines)
                        .frame(width: whole.width, height: whole.height)
                        .modifier(
                            Scrolling(
                                height: whole.height,
                                viewport: viewport.size,
                                fade: lineStyle.labelFontSize * 3,
                                last: all.last?.id,
                                count: all.count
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

    /// The phases' boxes, the lifelines and the messages over them, and the
    /// phases' titles, with the top of the timeline at the top of the view.
    private func timeline(
        _ participants: [NodeID],
        _ messages: [ResolvedMessage],
        _ phases: [ResolvedPhase],
        places: [SequencePart: CGRect],
        appeared: [DrawnLineID: CGFloat]
    ) -> some View {
        let whole = places[.timeline] ?? .zero
        func place(_ part: SequencePart) -> CGRect? {
            places[part]?.offsetBy(dx: -whole.minX, dy: -whole.minY)
        }

        /// The boxes `phase` is in, which it is drawn inside and never past, as
        /// a cluster's elements are: it is where it ends up at once, while the
        /// boxes grow towards it.
        func around(_ phase: ResolvedPhase) -> Within {
            let boxes = phase.outer.compactMap { place(.box($0)) }
            return Within(bounds: boxes.dropFirst().reduce(boxes.first) { $0?.intersection($1) })
        }

        return ZStack {
            ForEach(phases) { phase in
                if let box = place(.box(phase.id)) {
                    ClusterBox(style: phase.style)
                        .frame(width: box.width, height: box.height)
                        .opacity(appeared[phase.id] ?? 1)
                        .position(x: box.midX, y: box.midY)
                        .clipShape(around(phase))
                        .transition(.identity)
                }
            }
            .allowsHitTesting(false)

            lines(
                participants,
                messages,
                except: phases.compactMap { phase in
                    place(.row(phase.id)).map { title in
                        // Opening as the title appears.
                        let height = (title.height + 8) * Swift.min(Swift.max(appeared[phase.id] ?? 1, 0), 1)
                        return CGRect(x: title.minX - 6, y: title.midY - height / 2, width: title.width + 12, height: height)
                    }
                },
                places: places,
                appeared: appeared
            )
            .allowsHitTesting(false)

            ForEach(phases) { phase in
                if let title = place(.row(phase.id)) {
                    PhaseTitle(phase: phase)
                        // Moved as one: a part of it on its way out would
                        // otherwise stay behind where the title was.
                        .geometryGroup()
                        .opacity(appeared[phase.id] ?? 1)
                        .modifier(HitWhereShown(y: title.midY))
                        .position(x: title.midX, y: title.midY)
                        .clipShape(around(phase))
                        .transition(.identity)
                }
            }
        }
    }

    /// The lifelines, which break off at the phases' `titles`, and the messages
    /// over them.
    private func lines(
        _ participants: [NodeID],
        _ messages: [ResolvedMessage],
        except titles: [CGRect],
        places: [SequencePart: CGRect],
        appeared: [DrawnLineID: CGFloat]
    ) -> some View {
        let whole = places[.timeline] ?? .zero
        let middles = participants.reduce(into: [NodeID: CGFloat]()) { middles, id in
            middles[id] = places[.participant(id)].map { $0.midX - whole.minX }
        }
        // Drawn again every frame only while something flows, as a figure is.
        let flowing = messages.contains { $0.style.flow != nil }

        return TimelineView(.animation(paused: !flowing || figureIsStill)) { clock in
            let time = flowing && !figureIsStill ? clock.date.timeIntervalSinceReferenceDate : 0
            ZStack {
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
                }
                .mask {
                    Except(titles: titles).fill(style: FillStyle(eoFill: true))
                }
                ForEach(messages) { row in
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

/// A row that is drawn, with what it takes to place and draw it.
enum ResolvedRow {
    case message(ResolvedMessage)
    case phase(ResolvedPhase)

    /// The rows of `timeline` between two of `participants`, no two of which
    /// are the same.
    @MainActor
    static func rows(
        of timeline: [TimelineRow],
        among participants: [NodeID],
        in lineStyle: LineStyle,
        _ clusterStyle: ClusterStyle = .standard
    ) -> [ResolvedRow] {
        let columns = Dictionary(uniqueKeysWithValues: zip(participants, participants.indices))

        /// The rows of a phase written at `place`, or of the whole timeline.
        func resolve(
            _ rows: [TimelineRow],
            in place: [LineKey.Step],
            inside outer: [DrawnLineID]
        ) -> [ResolvedRow] {
            rows.compactMap { row in
                let key = row.key(in: place)
                // Where it is written already tells it from others that say
                // the same.
                let id = DrawnLineID(key: key, occurrence: 0)
                switch row.content {
                case .message(let message):
                    guard let from = columns[message.from], let to = columns[message.to] else {
                        return nil
                    }
                    let style = message.style(in: lineStyle)
                    return .message(ResolvedMessage(id: id, message: message, from: from, to: to, style: style))
                case .phase(let phase):
                    let inside = resolve(phase.rows, in: key.place, inside: outer + [id])
                    guard !inside.isEmpty else {
                        return nil
                    }
                    return .phase(ResolvedPhase(id: id, phase: phase, rows: inside, outer: outer, style: phase.style(in: clusterStyle)))
                }
            }
        }
        return resolve(timeline, in: [], inside: [])
    }

    /// What the layout needs to know of the row.
    var shape: SequenceGeometry.Row {
        switch self {
        case .message(let message): .message(message.id, message.arrow)
        case .phase(let phase): .phase(phase.id, phase.box)
        }
    }
}

extension [ResolvedRow] {
    /// The rows that show, those in expanded phases among them, from first to
    /// last, each phase before those in it.
    var visible: [ResolvedRow] {
        flatMap { row -> [ResolvedRow] in
            switch row {
            case .message: [row]
            case .phase(let phase): [row] + (phase.isCollapsed ? [] : phase.rows.visible)
            }
        }
    }

    /// The rows in collapsed phases, which do not show.
    var hidden: [ResolvedRow] {
        flatMap { row -> [ResolvedRow] in
            switch row {
            case .message: []
            case .phase(let phase): phase.isCollapsed ? phase.rows.all : phase.rows.hidden
            }
        }
    }

    /// The messages among these rows, leaving what is in a phase to the phase.
    var messages: [ResolvedMessage] {
        compactMap { row in
            if case .message(let message) = row {
                message
            }
            else {
                nil
            }
        }
    }

    /// The phases among these rows, leaving what is in a phase to the phase.
    var phases: [ResolvedPhase] {
        compactMap { row in
            if case .phase(let phase) = row {
                phase
            }
            else {
                nil
            }
        }
    }

    /// Every row, whether it shows or not, each phase before those in it.
    var all: [ResolvedRow] {
        flatMap { row -> [ResolvedRow] in
            switch row {
            case .message: [row]
            case .phase(let phase): [row] + phase.rows.all
            }
        }
    }
}

extension ResolvedRow: Identifiable {
    var id: DrawnLineID {
        switch self {
        case .message(let message): message.id
        case .phase(let phase): phase.id
        }
    }
}

/// A phase that is drawn.
struct ResolvedPhase: Identifiable {
    let id: DrawnLineID
    let phase: Phase
    let rows: [ResolvedRow]

    /// The phases it is in, from the outermost in.
    let outer: [DrawnLineID]

    let style: ClusterStyle

    var isCollapsed: Bool {
        phase.isCollapsed
    }

    /// What the layout needs to know of the phase.
    var box: SequenceGeometry.Box {
        SequenceGeometry.Box(
            rows: rows.map(\.shape),
            isCollapsed: isCollapsed,
            padding: style.padding,
            titleSpacing: style.titleSpacing,
            titleAlignment: style.titleAlignment
        )
    }
}

/// A message that is drawn.
struct ResolvedMessage: Identifiable {
    let id: DrawnLineID
    let message: Message

    /// The columns it is between.
    let from: Int
    let to: Int

    let style: LineStyle

    /// What the layout needs to know of the message.
    var arrow: SequenceGeometry.Arrow {
        SequenceGeometry.Arrow(
            from: from,
            to: to,
            labelPadding: style.labelPadding,
            clearance: Swift.max(style.arrowHead.size ?? style.width * 5, style.labelPadding) * 1.5,
            loop: CGSize(width: style.labelFontSize * 2, height: style.labelFontSize * 1.5)
        )
    }

    /// The message's arrow, between two lifelines, given where its words go.
    func route(from: CGFloat, to: CGFloat, label: CGRect) -> RoutedLine {
        let loop = arrow.loop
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

/// A row's words, to be measured: a phase's title, or a message's as
/// ``LineView`` sets them.
private struct RowWords: View {
    let row: ResolvedRow

    var body: some View {
        switch row {
        case .message(let message): MessageLabel(row: message)
        case .phase(let phase): PhaseTitle(phase: phase)
        }
    }
}

/// A phase's title, as its style sets it.
private struct PhaseTitle: View {
    let phase: ResolvedPhase

    var body: some View {
        phase.phase.title()
            .font(.system(size: phase.style.titleSize, weight: phase.style.titleWeight))
            .foregroundStyle(phase.style.titleColor)
            .fixedSize()
    }
}

private struct MessageLabel: View {
    let row: ResolvedMessage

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

/// What is in `bounds`, or everything there is if it is in none.
private struct Within: Shape {
    let bounds: CGRect?

    func path(in rect: CGRect) -> Path {
        // Well past the edges, for a box at one to have all of its outline.
        Path(bounds ?? rect.insetBy(dx: -100, dy: -100))
    }
}

/// Everywhere but where the titles of phases are.
private struct Except: Shape {
    let titles: [CGRect]

    func path(in rect: CGRect) -> Path {
        Path { path in
            // Well past the edges, which lifelines are drawn up to.
            path.addRect(rect.insetBy(dx: -100, dy: -100))
            for title in titles {
                path.addRect(title)
            }
        }
    }
}

extension EnvironmentValues {
    /// How much of the timeline shows, from the top of it, or `nil` if all of
    /// it does.
    @Entry fileprivate var shownTimeline: ClosedRange<CGFloat>?
}

/// Has a view in the timeline take clicks only while the part of it at `y`
/// shows: a mask hides what is scrolled away, but leaves it to be clicked,
/// behind the participants.
private struct HitWhereShown: ViewModifier {
    let y: CGFloat

    @Environment(\.shownTimeline) private var shown

    func body(content: Content) -> some View {
        content.allowsHitTesting(shown?.contains(y) ?? true)
    }
}

/// Shows as much of a timeline as fits, scrolled, and fading out at an edge
/// there is more past.
///
/// The timeline is not in the scroll view, but drawn over an empty one that
/// says how far to move it: `ImageRenderer`, which draws a deck's thumbnails
/// and PDFs, leaves out whatever is in a scroll view. Over it rather than
/// beneath, or no click would reach the title of a phase; the rest of the
/// timeline takes none, and leaves the scroll view what is over it.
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
            .environment(\.shownTimeline, isCut ? scrolled...(scrolled + viewport.height) : nil)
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
            .background {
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
