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
///         Reply(from: .api, to: .app, "200 OK")
///         Reply(from: .app, to: .user, "Done")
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

/// One row of a diagram's timeline: a ``Message`` or a ``Reply``.
public struct TimelineRow: Sendable {
    let from: NodeID
    let to: NodeID
    let label: String?
    let style: LineStyle?
    let isReply: Bool

    init(from: NodeID, to: NodeID, label: String?, style: LineStyle?, isReply: Bool) {
        // A side means nothing here: a message goes from lifeline to lifeline.
        self.from = from.node
        self.to = to.node
        self.label = label
        self.style = style
        self.isReply = isReply
    }

    /// What the row is known by from one drawing to the next, but for others
    /// that say the same.
    var key: LineKey {
        LineKey(route: [from, to], name: .label(label))
    }

    /// How the row is drawn, in a diagram whose lines are drawn as `diagram`.
    func style(in diagram: LineStyle) -> LineStyle {
        if let style {
            return style
        }
        guard isReply, diagram.dash.isEmpty else {
            return diagram
        }
        var dashed = diagram
        dashed.dash = [diagram.width * 3, diagram.width * 3]
        return dashed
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
public struct Message: Sendable {
    let row: TimelineRow

    /// Creates a message.
    ///
    /// - Parameters:
    ///   - from: Who sends it.
    ///   - to: Who it is sent to.
    ///   - label: The words above the arrow.
    ///   - style: How the arrow looks. Defaults to the diagram's line style.
    public init(from: NodeID, to: NodeID, _ label: String? = nil, style: LineStyle? = nil) {
        row = TimelineRow(from: from, to: to, label: label, style: style, isReply: false)
    }
}

/// An answer to a ``Message``, drawn as one is, but dashed.
public struct Reply: Sendable {
    let row: TimelineRow

    /// Creates a reply.
    ///
    /// - Parameters:
    ///   - from: Who answers.
    ///   - to: Who is answered.
    ///   - label: The words above the arrow.
    ///   - style: How the arrow looks. Defaults to the diagram's line style,
    ///     dashed; a style given here is drawn as it is.
    public init(from: NodeID, to: NodeID, _ label: String? = nil, style: LineStyle? = nil) {
        row = TimelineRow(from: from, to: to, label: label, style: style, isReply: true)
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
@resultBuilder
public enum TimelineBuilder {
    /// Takes a message.
    public static func buildExpression(_ message: Message) -> [TimelineRow] {
        [message.row]
    }

    /// Takes a reply.
    public static func buildExpression(_ reply: Reply) -> [TimelineRow] {
        [reply.row]
    }

    /// Takes a ready-made array of rows.
    public static func buildExpression(_ rows: [TimelineRow]) -> [TimelineRow] {
        rows
    }

    /// Gathers everything the block produced.
    public static func buildBlock(_ rows: [TimelineRow]...) -> [TimelineRow] {
        rows.flatMap { $0 }
    }

    /// Keeps the rows an `if` may or may not have reached.
    public static func buildOptional(_ rows: [TimelineRow]?) -> [TimelineRow] {
        rows ?? []
    }

    /// Takes the `if` branch of an `if`/`else`.
    public static func buildEither(first rows: [TimelineRow]) -> [TimelineRow] {
        rows
    }

    /// Takes the `else` branch of an `if`/`else`.
    public static func buildEither(second rows: [TimelineRow]) -> [TimelineRow] {
        rows
    }

    /// Gathers the rows a `for` produced.
    public static func buildArray(_ rows: [[TimelineRow]]) -> [TimelineRow] {
        rows.flatMap { $0 }
    }
}
