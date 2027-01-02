import SwiftUI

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
            inside outer: [DrawnLineID],
            isHidden: Bool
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
                    return .message(ResolvedMessage(id: id, message: message, from: from, to: to, outer: outer, isHidden: isHidden, style: style))
                case .phase(let phase):
                    let inside = resolve(phase.rows, in: key.place, inside: outer + [id], isHidden: isHidden || phase.isCollapsed)
                    guard !inside.isEmpty else {
                        return nil
                    }
                    return .phase(
                        ResolvedPhase(id: id, phase: phase, rows: inside, outer: outer, isHidden: isHidden, style: phase.style(in: clusterStyle))
                    )
                }
            }
        }
        return resolve(timeline, in: [], inside: [], isHidden: false)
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
    /// Every row, whether it shows or not, each phase before those in it.
    var all: [ResolvedRow] {
        flatMap { row -> [ResolvedRow] in
            switch row {
            case .message: [row]
            case .phase(let phase): [row] + phase.rows.all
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
}

extension ResolvedRow: Identifiable {
    var id: DrawnLineID {
        switch self {
        case .message(let message): message.id
        case .phase(let phase): phase.id
        }
    }

    /// What it is scrolled to by, if it is to be.
    var scrollID: RowID? {
        switch self {
        case .message(let message): message.message.id
        case .phase(let phase): phase.phase.id
        }
    }

    /// Whether it is in a collapsed phase, and so does not show.
    var isHidden: Bool {
        switch self {
        case .message(let message): message.isHidden
        case .phase(let phase): phase.isHidden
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

    /// Whether any of those is collapsed.
    let isHidden: Bool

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

    /// The phases it is in, from the outermost in.
    let outer: [DrawnLineID]

    /// Whether any of those is collapsed.
    let isHidden: Bool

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
