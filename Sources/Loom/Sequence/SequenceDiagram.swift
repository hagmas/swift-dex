import SwiftUI

/// Who says what to whom, in order: participants side by side, and the
/// messages between them from the top down.
///
/// ```swift
/// struct Checkout: SequenceDiagram {
///     var participants: [any NodeContent] {
///         TextNode(.user, title: "User")
///         TextNode(.app, title: "App")
///         TextNode(.api, title: "API")
///     }
///
///     var timeline: [TimelineRow] {
///         Message(from: .user, to: .app, "Buy")
///         Message(from: .app, to: .api, "POST /pay")
///         Message(from: .api, to: .api, "Validate")
///         Message(from: .api, to: .app, "200 OK")
///         Message(from: .app, to: .user, "Done")
///     }
/// }
///
/// SequenceDiagramView(Checkout())
/// ```
///
/// Like a ``Figure``, a diagram is a plain value. Give it what it changes with
/// as a property, and have `participants` and `timeline` follow from it: a
/// message added in an animation draws itself in while the others make room.
public protocol SequenceDiagram {
    /// Who takes part, from the leading side to the trailing one.
    ///
    /// Any ``Node`` can be one, with a style of its own or without. They show
    /// above the timeline, or above and below it — see
    /// ``SequenceParticipants``.
    @ParticipantBuilder var participants: [any NodeContent] { get }

    /// What passes between them, from first to last.
    ///
    /// A message to or from someone who is not among the participants is not
    /// drawn, and takes up no room.
    @TimelineBuilder var timeline: [TimelineRow] { get }

    /// Which row to show when there is no room for all of the timeline.
    /// Defaults to none.
    ///
    /// The timeline moves there as this changes, in the animation the diagram
    /// is changed in, and keeps the row there as what is around it changes,
    /// until it is scrolled by hand. It goes to no other row by itself: not to
    /// one that is added, nor to a phase that expands. With none, or one that
    /// does not show, it stays where it is.
    var scrollTarget: TimelineTarget? { get }
}

public extension SequenceDiagram {
    var scrollTarget: TimelineTarget? { nil }

    /// What is wrong with the diagram's participants, if anything: two with
    /// the same identity, of which only the first is drawn, or one named with
    /// a side.
    func issues() -> [FigureIssue] {
        let ids = participants.map(\.id)
        var seen = Set<NodeID>()
        let duplicates = ids.filter { !seen.insert($0).inserted }.map(FigureIssue.duplicateNodeID)
        return duplicates + ids.filter { $0.edge != nil }.map(FigureIssue.nodeNamedWithASide)
    }
}

/// Something one participant sends another, drawn as an arrow with its words
/// above it.
///
/// Sent to whoever it is from, it goes out from the lifeline and comes back:
///
/// ```swift
/// Message(from: .api, to: .api, "Validate")
/// ```
///
/// What a kind of message looks like is for each diagram to say. One that
/// dashes its replies can have a function for them, which changes the
/// diagram's line style and so keeps its colour and width:
///
/// ```swift
/// func reply(from: NodeID, to: NodeID, _ label: String) -> Message {
///     Message(from: from, to: to, label) { $0.dash = [5, 5] }
/// }
/// ```
public struct Message: Sendable {
    let from: NodeID
    let to: NodeID
    let label: String?

    /// What it is scrolled to by, if it is to be.
    private(set) var id: RowID?

    /// Makes the diagram's line style the message's own.
    let restyle: @Sendable (inout LineStyle) -> Void

    /// Creates a message.
    ///
    /// - Parameters:
    ///   - from: Who sends it.
    ///   - to: Who it is sent to.
    ///   - label: The words above the arrow.
    ///   - style: How the arrow looks, in place of the diagram's line style.
    ///     Defaults to the diagram's.
    public init(from: NodeID, to: NodeID, _ label: String? = nil, style: LineStyle? = nil) {
        self.init(from: from, to: to, label) { $0 = style ?? $0 }
    }

    /// Creates a message drawn in the diagram's line style, but for what
    /// `restyle` changes.
    ///
    /// - Parameters:
    ///   - from: Who sends it.
    ///   - to: Who it is sent to.
    ///   - label: The words above the arrow.
    ///   - restyle: Changes the diagram's line style for this message.
    public init(
        from: NodeID,
        to: NodeID,
        _ label: String? = nil,
        restyle: @escaping @Sendable (inout LineStyle) -> Void
    ) {
        // A side means nothing here: a message goes from lifeline to lifeline.
        self.from = from.node
        self.to = to.node
        self.label = label
        self.restyle = restyle
    }

    /// The message, for a ``TimelineTarget`` to name it by `id`.
    ///
    /// Only what is scrolled to needs one. Of two with the same, the first is
    /// scrolled to.
    public func id(_ id: some Hashable & Sendable) -> Message {
        var message = self
        message.id = RowID(value: id)
        return message
    }

    /// How the message is drawn, in a diagram whose lines are drawn as
    /// `diagram`.
    func style(in diagram: LineStyle) -> LineStyle {
        var style = diagram
        restyle(&style)
        return style
    }
}

/// A box around some of a timeline's rows, to show that they belong together
/// and to hide them behind their title.
///
/// ```swift
/// Message(from: .user, to: .app, "Buy")
/// Phase("Payment", isCollapsed: step < 2) {
///     Message(from: .app, to: .api, "POST /pay")
///     Phase("Retry") {
///         Message(from: .app, to: .api, "POST /pay")
///     }
/// }
/// ```
///
/// A phase holds messages and other phases. Collapsed, only its title shows,
/// in a box as wide as before, and what comes after moves up. The participants
/// stay as far apart as what is in it needs, so that they do not move as it
/// expands.
///
/// It is drawn as the diagram says and collapses nothing by itself: whoever
/// makes the diagram keeps whether it is. To have a click on the title expand
/// it, give it a title that is a button:
///
/// ```swift
/// struct Checkout: SequenceDiagram {
///     @Binding var isPaymentCollapsed: Bool
///
///     var timeline: [TimelineRow] {
///         Phase(isCollapsed: isPaymentCollapsed) {
///             Message(from: .app, to: .api, "POST /pay")
///         } title: {
///             Button("Payment") {
///                 withAnimation { isPaymentCollapsed.toggle() }
///             }
///             .buttonStyle(.plain)
///         }
///     }
/// }
/// ```
///
/// To point one out in a timeline there is no room for all of, scroll to it
/// with the diagram's ``SequenceDiagram/scrollTarget``, and fade the others
/// with ``opacity(_:)``.
///
/// Its look is the ``ClusterStyle`` around the diagram, as a figure's
/// ``Cluster`` has. It can have one of its own, or change some of the
/// diagram's, with `clusterStyle`. One with nothing in it that is drawn is not
/// drawn either.
public struct Phase: Sendable {
    /// The words it is titled with, unless its title is a view.
    let name: String?

    let title: @MainActor @Sendable () -> AnyView
    let isCollapsed: Bool
    let rows: [TimelineRow]

    /// What it is scrolled to by, if it is to be.
    private(set) var id: RowID?

    /// How much of the phase, and of everything in it, shows through.
    private(set) var opacity: Double = 1

    /// Makes the diagram's cluster style the phase's own.
    private(set) var restyle: @Sendable (inout ClusterStyle) -> Void = { _ in }

    /// Creates a phase titled with words.
    ///
    /// - Parameters:
    ///   - title: Words across the top of the box.
    ///   - isCollapsed: Whether only the title shows.
    ///   - rows: The messages and phases in it, from first to last.
    public init(
        _ title: String,
        isCollapsed: Bool = false,
        @TimelineBuilder rows: () -> [TimelineRow]
    ) {
        self.name = title
        self.title = { AnyView(Text(title)) }
        self.isCollapsed = isCollapsed
        self.rows = rows()
    }

    /// Creates a phase titled with a view.
    ///
    /// The title is made a second time, unseen, to measure it. State it keeps
    /// to itself is not shared between the two, so what changes its size has
    /// to come from the diagram.
    ///
    /// A title takes clicks, for a button to be one.
    ///
    /// - Parameters:
    ///   - isCollapsed: Whether only the title shows.
    ///   - rows: The messages and phases in it, from first to last.
    ///   - title: What is across the top of the box.
    public init(
        isCollapsed: Bool = false,
        @TimelineBuilder rows: () -> [TimelineRow],
        @ViewBuilder title: @escaping @MainActor @Sendable () -> some View
    ) {
        self.name = nil
        self.title = { AnyView(title()) }
        self.isCollapsed = isCollapsed
        self.rows = rows()
    }

    /// The phase, for a ``TimelineTarget`` to name it by `id`.
    ///
    /// Only what is scrolled to needs one. Of two with the same, the first is
    /// scrolled to.
    public func id(_ id: some Hashable & Sendable) -> Phase {
        var phase = self
        phase.id = RowID(value: id)
        return phase
    }

    /// The phase, and everything in it, drawn with some of what is behind it
    /// showing through, from `0`, unseen, to `1`.
    ///
    /// It takes the room it did. The lifelines are no part of it, and stay as
    /// they are.
    public func opacity(_ opacity: Double) -> Phase {
        var phase = self
        phase.opacity *= opacity
        return phase
    }

    /// The phase, drawn in `style` in place of the diagram's cluster style.
    ///
    /// Only this phase is: the phases in it are still drawn in the diagram's.
    public func clusterStyle(_ style: ClusterStyle) -> Phase {
        clusterStyle { $0 = style }
    }

    /// The phase, drawn in the diagram's cluster style but for what `restyle`
    /// changes.
    ///
    /// ```swift
    /// Phase("Paid") {
    ///     Message(from: .api, to: .app, "200 OK")
    /// }
    /// .clusterStyle { $0.stroke = .green }
    /// ```
    ///
    /// Only this phase changes: the phases in it start from the diagram's
    /// style too. Where several are given, the first has the last word, as the
    /// one nearest a ``Cluster`` has.
    public func clusterStyle(_ restyle: @escaping @Sendable (inout ClusterStyle) -> Void) -> Phase {
        var phase = self
        phase.restyle = { [earlier = self.restyle] style in
            restyle(&style)
            earlier(&style)
        }
        return phase
    }

    /// How the phase is drawn, in a diagram whose clusters are drawn as
    /// `diagram`.
    func style(in diagram: ClusterStyle) -> ClusterStyle {
        var style = diagram
        restyle(&style)
        return style
    }
}

/// One row of a diagram's timeline: what it is, and where in the timeline it
/// is written. ``TimelineBuilder`` makes them.
public struct TimelineRow: Sendable {
    /// What a row can be.
    ///
    /// Closed, as a figure's arrangement is: each is laid out and drawn in a
    /// way of its own.
    enum Content: Sendable {
        case message(Message)
        case phase(Phase)
    }

    let content: Content

    /// Where the row is written, from the outermost block of its phase in, or
    /// of the timeline if it is in none.
    ///
    /// Which statement of a block it is in, which branch of an `if`, and which
    /// of those that say the same in a `for`.
    private(set) var place: [LineKey.Step] = []

    init(_ content: Content) {
        self.content = content
    }

    /// What the row is known by from one drawing to the next, in a phase
    /// written at `phase`.
    ///
    /// A phase is known by where it is written alone, so that it can change
    /// its title and stay the same one.
    func key(in phase: [LineKey.Step] = []) -> LineKey {
        switch content {
        case .message(let message):
            LineKey(route: [message.from, message.to], name: .label(message.label), place: phase + place)
        case .phase:
            LineKey(route: [], name: .label(nil), place: phase + place)
        }
    }

    /// The row, written in the part `step` of what is around it.
    func placed(in step: LineKey.Step) -> TimelineRow {
        var row = self
        row.place.insert(step, at: 0)
        return row
    }
}

/// Collects the participants of a diagram written as a block.
@resultBuilder
public enum ParticipantBuilder {
    /// Takes a participant written on its own.
    public static func buildExpression(_ participant: any NodeContent) -> [any NodeContent] {
        [participant]
    }

    /// Takes a ready-made array of participants.
    public static func buildExpression(_ participants: [any NodeContent]) -> [any NodeContent] {
        participants
    }

    /// Gathers everything the block produced.
    public static func buildBlock(_ participants: [any NodeContent]...) -> [any NodeContent] {
        participants.flatMap { $0 }
    }

    /// Keeps the participants an `if` may or may not have reached.
    public static func buildOptional(_ participants: [any NodeContent]?) -> [any NodeContent] {
        participants ?? []
    }

    /// Takes the `if` branch of an `if`/`else`.
    public static func buildEither(first participants: [any NodeContent]) -> [any NodeContent] {
        participants
    }

    /// Takes the `else` branch of an `if`/`else`.
    public static func buildEither(second participants: [any NodeContent]) -> [any NodeContent] {
        participants
    }

    /// Gathers the participants a `for` produced.
    public static func buildArray(_ participants: [[any NodeContent]]) -> [any NodeContent] {
        participants.flatMap { $0 }
    }
}

/// Collects the rows of a timeline written as a block.
///
/// Each row is marked with where it is written, which is what tells it apart
/// from others that say the same, as SwiftUI tells views apart: a message in
/// the `else` of an `if` is another than the same one in the `if`, and is
/// drawn in anew when the one gives way to the other. What a `for` makes is
/// all written in one place, and told apart by what it says, a phase by the
/// words of its title, then by counting those that say the same. Not by which time around it is: a row added ahead
/// would then make every other a new one.
@resultBuilder
public enum TimelineBuilder {
    /// Takes a message.
    public static func buildExpression(_ message: Message) -> [TimelineRow] {
        [TimelineRow(.message(message))]
    }

    /// Takes a phase.
    public static func buildExpression(_ phase: Phase) -> [TimelineRow] {
        [TimelineRow(.phase(phase))]
    }

    /// Takes a ready-made array of rows.
    public static func buildExpression(_ rows: [TimelineRow]) -> [TimelineRow] {
        counted(rows)
    }

    /// Gathers everything the block produced.
    public static func buildBlock(_ rows: [TimelineRow]...) -> [TimelineRow] {
        rows.enumerated().flatMap { index, rows in rows.map { $0.placed(in: .index(index)) } }
    }

    /// Keeps the rows an `if` may or may not have reached.
    public static func buildOptional(_ rows: [TimelineRow]?) -> [TimelineRow] {
        rows ?? []
    }

    /// Takes the `if` branch of an `if`/`else`.
    public static func buildEither(first rows: [TimelineRow]) -> [TimelineRow] {
        rows.map { $0.placed(in: .index(0)) }
    }

    /// Takes the `else` branch of an `if`/`else`.
    public static func buildEither(second rows: [TimelineRow]) -> [TimelineRow] {
        rows.map { $0.placed(in: .index(1)) }
    }

    /// Gathers the rows a `for` produced.
    public static func buildArray(_ rows: [[TimelineRow]]) -> [TimelineRow] {
        counted(rows.flatMap { $0 })
    }

    /// Marks each row with how many before it are known by the same.
    private static func counted(_ rows: [TimelineRow]) -> [TimelineRow] {
        struct Said: Hashable {
            let key: LineKey
            let title: String?
        }
        var seen: [Said: Int] = [:]
        return rows.map { row in
            let title: String? =
                switch row.content {
                case .message: nil
                case .phase(let phase): phase.name
                }
            let count = seen[Said(key: row.key(), title: title), default: 0]
            seen[Said(key: row.key(), title: title)] = count + 1
            return switch row.content {
            case .message: row.placed(in: .index(count))
            // What is in a phase is known by the phase's place, which has to
            // tell it from the others.
            case .phase: row.placed(in: .phase(title, count))
            }
        }
    }
}
