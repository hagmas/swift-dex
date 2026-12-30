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
    /// Any ``Node`` can be one. Each is drawn twice, above the timeline and
    /// below it.
    @ParticipantBuilder var participants: [any NodeContent] { get }

    /// What passes between them, from first to last.
    ///
    /// A message to or from someone who is not among the participants is not
    /// drawn, and takes up no room.
    @TimelineBuilder var timeline: [TimelineRow] { get }
}

public extension SequenceDiagram {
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

    /// How the message is drawn, in a diagram whose lines are drawn as
    /// `diagram`.
    func style(in diagram: LineStyle) -> LineStyle {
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
    }

    let content: Content

    /// Where the row is written, from the outermost block in: which statement
    /// of a block it is in, which branch of an `if`, and which of those that
    /// say the same in a `for`.
    private(set) var place: [Int] = []

    init(_ content: Content) {
        self.content = content
    }

    /// What the row is known by from one drawing to the next.
    var key: LineKey {
        switch content {
        case .message(let message):
            LineKey(route: [message.from, message.to], name: .label(message.label), place: place)
        }
    }

    /// The row, written in the part `index` of what is around it.
    func placed(in index: Int) -> TimelineRow {
        var row = self
        row.place.insert(index, at: 0)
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
/// all written in one place, and told apart by what it says, then by counting
/// those that say the same. Not by which time around it is: a row added ahead
/// would then make every other a new one.
@resultBuilder
public enum TimelineBuilder {
    /// Takes a message.
    public static func buildExpression(_ message: Message) -> [TimelineRow] {
        [TimelineRow(.message(message))]
    }

    /// Takes a ready-made array of rows.
    public static func buildExpression(_ rows: [TimelineRow]) -> [TimelineRow] {
        counted(rows)
    }

    /// Gathers everything the block produced.
    public static func buildBlock(_ rows: [TimelineRow]...) -> [TimelineRow] {
        rows.enumerated().flatMap { index, rows in rows.map { $0.placed(in: index) } }
    }

    /// Keeps the rows an `if` may or may not have reached.
    public static func buildOptional(_ rows: [TimelineRow]?) -> [TimelineRow] {
        rows ?? []
    }

    /// Takes the `if` branch of an `if`/`else`.
    public static func buildEither(first rows: [TimelineRow]) -> [TimelineRow] {
        rows.map { $0.placed(in: 0) }
    }

    /// Takes the `else` branch of an `if`/`else`.
    public static func buildEither(second rows: [TimelineRow]) -> [TimelineRow] {
        rows.map { $0.placed(in: 1) }
    }

    /// Gathers the rows a `for` produced.
    public static func buildArray(_ rows: [[TimelineRow]]) -> [TimelineRow] {
        counted(rows.flatMap { $0 })
    }

    /// Marks each row with how many before it are known by the same.
    private static func counted(_ rows: [TimelineRow]) -> [TimelineRow] {
        var seen: [LineKey: Int] = [:]
        return rows.map { row in
            let count = seen[row.key, default: 0]
            seen[row.key] = count + 1
            return row.placed(in: count)
        }
    }
}
