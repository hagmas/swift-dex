import SwiftUI

/// Draws a ``SequenceDiagram``.
///
/// ```swift
/// SequenceDiagramView(Checkout())
///     .nodeStyle(.service)
///     .lineStyle(.request)
/// ```
///
/// Its participants are drawn in the ``NodeStyle`` around it, but for those
/// with a style of their own, and its messages
/// in the ``LineStyle``, as a figure's nodes and lines are. The lifelines take
/// after the messages, only fainter.
///
/// The participants always show, above the timeline, and below it too if asked
/// to with ``SequenceParticipants/aboveAndBelow``. A timeline there is no room
/// for scrolls, fading out where there is more of it. It follows a message
/// added at its end, moves to show a phase that expands, and brings one that is
/// focused on to the middle. To have the whole of it drawn regardless, past the room there is,
/// say ``SequenceOverflow/visible``.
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
    private let shown: SequenceParticipants

    @Environment(\.lineStyle) private var lineStyle
    @Environment(\.clusterStyle) private var clusterStyle
    @Environment(\.figureAnimation) private var figureAnimation
    @Environment(\.isInsideFigure) private var isInsideFigure
    @Environment(\.isStaticRendering) private var isStaticRendering
    @Environment(\.figureIsWhole) private var figureIsWhole
    @Environment(\.figureSizeAction) private var figureSizeAction
    @Environment(\.figureExtentAction) private var figureExtentAction

    /// How many times the rows have finished making room, which is what
    /// messages appearing in phases wait for — see ``LinePhaseTracker``.
    @State private var finished = 0
    @State private var phaseTracker = LinePhaseTracker()
    @State private var position = TimelinePosition.start

    /// Draws a diagram.
    ///
    /// - Parameters:
    ///   - diagram: The diagram to draw.
    ///   - spacing: The least space between two participants. They are held
    ///     further apart where the words between them need it.
    ///   - rowSpacing: The space between one message and the next.
    ///   - overflow: What becomes of a timeline there is no room for.
    ///   - participants: Where the participants show.
    public init(
        _ diagram: Content,
        spacing: CGFloat = 48,
        rowSpacing: CGFloat = 20,
        overflow: SequenceOverflow = .scroll,
        participants: SequenceParticipants = .above
    ) {
        self.diagram = diagram
        self.spacing = spacing
        self.rowSpacing = rowSpacing
        self.overflow = overflow
        self.shown = participants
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

        // Cut down to the room there is, if that is less than it takes.
        let isCut = overflow == .scroll && !figureIsWhole && !isInsideFigure

        let focused = Set(phases.filter(\.phase.isFocused).map(\.id))
        let fade = lineStyle.labelFontSize * 3

        return SequenceLayout(
            participants: participants.map(\.id),
            rows: rows.map(\.shape),
            spacing: spacing,
            rowSpacing: rowSpacing,
            shown: shown,
            isCut: isCut,
            position: position,
            focused: focused,
            fade: fade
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
            Color.clear.sequencePart(.offset)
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
                            SequenceScrolling(
                                position: $position,
                                offset: offset(in: places),
                                height: whole.height,
                                viewport: viewport.size,
                                reach: Swift.min(fade, viewport.height / 3),
                                rows: SequenceScrolling.Rows(
                                    last: all.last?.id,
                                    count: all.count,
                                    expanded: Set(phases.filter { !$0.isCollapsed }.map(\.id)),
                                    focused: focused
                                )
                            )
                        )
                        .position(x: viewport.midX, y: viewport.midY)

                    // Hung from the end of the timeline, wherever it is on
                    // its way to.
                    ForEach(shown == .aboveAndBelow ? participants : [], id: \.id) { participant in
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

    /// How far down the timeline is shown from, this frame.
    private func offset(in places: [SequencePart: CGRect]) -> CGFloat {
        // Under someone's hand it is where they have it: what is left of a move
        // they took hold of it in would still be added to where it is laid out.
        if case .at(let offset, let isPastEnd) = position {
            let end = (places[.timeline]?.height ?? 0) - (places[.viewport]?.height ?? 0)
            return isPastEnd ? offset : Swift.min(offset, Swift.max(end, 0))
        }
        return (places[.offset]?.minY ?? 0) - (places[.timeline]?.minY ?? 0)
    }

    private func head(_ participant: any NodeContent) -> AnyView {
        func framed(_ participant: some NodeContent) -> AnyView {
            AnyView(
                NodeFrame(id: participant.id, content: participant.body)
                    .transformEnvironment(\.nodeStyle) { (participant as? any StyledContent)?.restyle(&$0) }
            )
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

        /// The boxes of the phases a row is in, which it is drawn inside and
        /// never past, as a cluster's elements are: it is where it ends up at
        /// once, while the boxes grow towards it.
        func inside(_ outer: [DrawnLineID]) -> Within {
            let boxes = outer.compactMap { place(.box($0)) }
            return Within(bounds: boxes.dropFirst().reduce(boxes.first) { $0?.intersection($1) })
        }

        let opacities = phases.reduce(into: [:]) { $0[$1.id] = $1.phase.opacity }
        /// How much of a row shows through, in the phases it is in.
        func opacity(_ outer: [DrawnLineID]) -> Double {
            outer.reduce(1) { $0 * (opacities[$1] ?? 1) }
        }

        return ZStack {
            ForEach(phases) { phase in
                if let box = place(.box(phase.id)) {
                    ClusterBox(style: phase.style)
                        .frame(width: box.width, height: box.height)
                        .opacity((appeared[phase.id] ?? 1) * opacity(phase.outer + [phase.id]))
                        .position(x: box.midX, y: box.midY)
                        .clipShape(inside(phase.outer))
                        .transition(.identity)
                }
            }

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
                appeared: appeared,
                inside: inside,
                opacity: opacity
            )

            ForEach(phases) { phase in
                if let title = place(.row(phase.id)) {
                    PhaseTitle(phase: phase)
                        // Moved as one: a part of it on its way out would
                        // otherwise stay behind where the title was.
                        .geometryGroup()
                        .opacity((appeared[phase.id] ?? 1) * opacity(phase.outer + [phase.id]))
                        .position(x: title.midX, y: title.midY)
                        .clipShape(inside(phase.outer))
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
        appeared: [DrawnLineID: CGFloat],
        inside: @escaping ([DrawnLineID]) -> Within,
        opacity: @escaping ([DrawnLineID]) -> Double
    ) -> some View {
        let whole = places[.timeline] ?? .zero
        // On to where the timeline stops showing, if it is moved past its end.
        let past = offset(in: places) + (places[.viewport]?.height ?? 0)
        let end = Swift.max(whole.height, past)
        let middles = participants.reduce(into: [NodeID: CGFloat]()) { middles, id in
            middles[id] = places[.participant(id)].map { $0.midX - whole.minX }
        }
        // Drawn again every frame only while something flows, as a figure is.
        let flowing = messages.contains { $0.style.flow != nil }

        return TimelineView(.animation(paused: !flowing || isStaticRendering)) { clock in
            let time = flowing && !isStaticRendering ? clock.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                ZStack {
                    ForEach(participants, id: \.self) { id in
                        if let x = middles[id] {
                            let line = Self.lifelineID(id)
                            LineView(
                                route: RoutedLine(
                                    id: line,
                                    line: 0,
                                    points: [CGPoint(x: x, y: 0), CGPoint(x: x, y: end)],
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
                        .opacity(opacity(row.outer))
                        .clipShape(inside(row.outer))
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

/// Where a sequence diagram's participants show.
public enum SequenceParticipants: Hashable, Sendable {
    /// Above the timeline.
    case above

    /// Above the timeline and again below it, each drawn twice. A view in a
    /// participant that keeps state keeps it separately in each.
    case aboveAndBelow
}

/// What becomes of a sequence diagram's timeline when there is no room for it.
public enum SequenceOverflow: Hashable, Sendable {
    /// It scrolls, and the participants stay where they are.
    case scroll

    /// All of it is drawn, past the room there is.
    case visible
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
