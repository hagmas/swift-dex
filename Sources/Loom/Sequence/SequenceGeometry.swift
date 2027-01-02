import SwiftUI

/// One of the parts a sequence diagram is laid out from.
enum SequencePart: Hashable {
    /// A participant, above the timeline.
    case participant(NodeID)

    /// A row of the timeline: where its words go, a phase's being its title.
    case row(DrawnLineID)

    /// A row in a collapsed phase, which does not show and is there only to be
    /// measured.
    case hidden(DrawnLineID)

    /// A phase's box.
    case box(DrawnLineID)

    /// As much of the timeline as there is room for.
    case viewport

    /// The whole timeline, were there room for it.
    case timeline

    /// Where the top of the viewport is on the timeline.
    case offset

    /// Everywhere the top of the viewport can go.
    case reach

    /// The whole diagram, were there room for it.
    case diagram
}

/// Where everything in a sequence diagram goes, worked out from how big its
/// participants and words are.
///
/// Measured from the diagram's top leading corner, with the timeline at its
/// full height.
struct SequenceGeometry {
    /// A row to place, but for how big its words are.
    enum Row {
        case message(DrawnLineID, Arrow)
        case phase(DrawnLineID, Box)
    }

    /// A message's arrow: between which two columns it runs, and the room it
    /// needs.
    struct Arrow {
        var from: Int
        var to: Int

        /// How far the words stand off the arrow.
        var labelPadding: CGFloat

        /// How much of the arrow has to show either side of the words.
        var clearance: CGFloat

        /// How far the arrow goes out, and how far down it comes back, when it
        /// is to whoever it is from.
        var loop: CGSize
    }

    /// A phase's box: what is in it, and the room around that.
    struct Box {
        /// At least one, or there would be nowhere to put the box.
        var rows: [Row]
        var isCollapsed: Bool
        var padding: EdgeInsets
        var titleSpacing: CGFloat
        var titleAlignment: HorizontalAlignment
    }

    /// The middle of each participant, across.
    private(set) var columns: [CGFloat] = []

    /// Where the words of each row that shows go, a phase's being its title,
    /// measured from the top of the timeline.
    private(set) var words: [DrawnLineID: CGRect] = [:]

    /// Where the box of each phase that shows goes, measured likewise.
    private(set) var boxes: [DrawnLineID: CGRect] = [:]

    /// From where to where each row that shows goes, down the timeline.
    private(set) var extents: [DrawnLineID: ClosedRange<CGFloat>] = [:]

    private(set) var width: CGFloat = 0
    private(set) var timelineHeight: CGFloat = 0

    /// How tall the participants are, above the timeline and below it alike.
    private(set) var participantHeight: CGFloat = 0

    private let sizes: [DrawnLineID: CGSize]
    private let rowSpacing: CGFloat

    /// - Parameters:
    ///   - participants: How big each participant is.
    ///   - rows: The rows, from first to last.
    ///   - sizes: How big each row's words are, those in a collapsed phase
    ///     too: they hold the participants apart all the same.
    ///   - spacing: The least space between two participants.
    ///   - rowSpacing: The space between one row and the next.
    init(
        participants: [CGSize],
        rows: [Row],
        sizes: [DrawnLineID: CGSize],
        spacing: CGFloat,
        rowSpacing: CGFloat
    ) {
        self.sizes = sizes
        self.rowSpacing = rowSpacing
        participantHeight = participants.map(\.height).max() ?? 0
        let widths = participants.map(\.width)
        placeColumns(widths, holding: rows, spacing: spacing)

        width = zip(columns, widths).map { $0 + $1 / 2 }.max() ?? 0
        // Past the last participant, a loop or a box is all that says how far
        // the diagram goes.
        width = Swift.max(width, rows.map { reach(of: $0).upperBound }.max() ?? 0)

        let end = place(rows, from: rowSpacing)
        // Between two arrows are the words of the second as well as the space.
        // After the last there are no words, and the space alone would leave
        // it crowded against the participants below.
        timelineHeight = rows.isEmpty ? end : end + rowSpacing * 2
    }

    /// Puts each column as near the last as it can be, once clear of it and of
    /// what is between it and any column before.
    private mutating func placeColumns(_ widths: [CGFloat], holding rows: [Row], spacing: CGFloat) {
        let all = rows.flatMap(\.flattened)
        // Between a box and the lifeline of someone who has no part in it.
        let gap = spacing / 4

        for index in widths.indices {
            var x = widths[index] / 2
            if index > 0 {
                x = columns[index - 1] + widths[index - 1] / 2 + spacing + widths[index] / 2
            }
            for row in all {
                switch row {
                case .message(let id, let arrow):
                    if arrow.from == arrow.to {
                        if arrow.from == index - 1 {
                            x = Swift.max(x, reach(of: row).upperBound + arrow.clearance)
                        }
                    }
                    else if Swift.max(arrow.from, arrow.to) == index {
                        let other = columns[Swift.min(arrow.from, arrow.to)]
                        x = Swift.max(x, other + size(id).width + arrow.clearance * 2)
                    }
                case .phase:
                    if row.span.lowerBound == index {
                        x = Swift.max(x, (index > 0 ? columns[index - 1] + gap : 0) + row.leading)
                    }
                    if row.span.upperBound == index - 1 {
                        x = Swift.max(x, reach(of: row).upperBound + gap)
                    }
                }
            }
            columns.append(x)
        }
    }

    /// How far a row reaches across, once the columns it is between are placed.
    ///
    /// The same for a phase whether it is collapsed or not.
    private func reach(of row: Row) -> ClosedRange<CGFloat> {
        switch row {
        case .message(let id, let arrow):
            let from = columns[arrow.from]
            let to = columns[arrow.to]
            if arrow.from == arrow.to {
                return from...(from + arrow.loop.width + arrow.labelPadding + size(id).width)
            }
            return Swift.min(from, to)...Swift.max(from, to)
        case .phase(let id, let box):
            let inside = box.rows.map { reach(of: $0) }
            let start = inside.map(\.lowerBound).min() ?? 0
            let end = Swift.max(inside.map(\.upperBound).max() ?? 0, start + size(id).width)
            return (start - box.padding.leading)...(end + box.padding.trailing)
        }
    }

    /// Places rows one below another, and returns where the last ends.
    private mutating func place(_ rows: [Row], from top: CGFloat) -> CGFloat {
        var y = top
        for (index, row) in rows.enumerated() {
            if index > 0 {
                y += rowSpacing
            }
            let start = y
            switch row {
            case .message(let id, let arrow):
                y = place(id, arrow, from: start)
                extents[id] = start...y
            case .phase(let id, let box):
                y = place(id, box, across: reach(of: row), from: start)
                extents[id] = start...y
            }
        }
        return y
    }

    private mutating func place(_ id: DrawnLineID, _ arrow: Arrow, from y: CGFloat) -> CGFloat {
        let size = size(id)
        if arrow.from == arrow.to {
            let height = Swift.max(size.height, arrow.loop.height)
            let x = columns[arrow.from] + arrow.loop.width + arrow.labelPadding
            words[id] = CGRect(origin: CGPoint(x: x, y: y + (height - size.height) / 2), size: size)
            return y + height
        }
        let middle = (columns[arrow.from] + columns[arrow.to]) / 2
        words[id] = CGRect(origin: CGPoint(x: middle - size.width / 2, y: y), size: size)
        return y + size.height + arrow.labelPadding
    }

    private mutating func place(
        _ id: DrawnLineID,
        _ box: Box,
        across reach: ClosedRange<CGFloat>,
        from top: CGFloat
    ) -> CGFloat {
        let size = size(id)
        let start = reach.lowerBound + box.padding.leading
        let end = reach.upperBound - box.padding.trailing
        let x: CGFloat =
            switch box.titleAlignment {
            case .leading: start
            case .trailing: end - size.width
            default: (start + end - size.width) / 2
            }
        words[id] = CGRect(origin: CGPoint(x: x, y: top + box.padding.top), size: size)

        var y = top + box.padding.top + size.height
        if box.isCollapsed {
            // The title alone, in the middle of the box.
            y += box.padding.top
        }
        else {
            y = place(box.rows, from: y + box.titleSpacing) + box.padding.bottom
        }
        boxes[id] = CGRect(x: reach.lowerBound, y: top, width: reach.upperBound - reach.lowerBound, height: y - top)
        return y
    }

    private func size(_ id: DrawnLineID) -> CGSize {
        sizes[id] ?? .zero
    }
}

private extension SequenceGeometry.Row {
    /// The row and every row in it, whether they show or not.
    var flattened: [SequenceGeometry.Row] {
        switch self {
        case .message: [self]
        case .phase(_, let box): [self] + box.rows.flatMap(\.flattened)
        }
    }

    /// The first and the last column the row has to do with.
    var span: ClosedRange<Int> {
        switch self {
        case .message(_, let arrow):
            return Swift.min(arrow.from, arrow.to)...Swift.max(arrow.from, arrow.to)
        case .phase(_, let box):
            let spans = box.rows.map(\.span)
            return (spans.map(\.lowerBound).min() ?? 0)...(spans.map(\.upperBound).max() ?? 0)
        }
    }

    /// How far the row goes out before its first column: the boxes around what
    /// is there, one inside another.
    var leading: CGFloat {
        guard case .phase(_, let box) = self else {
            return 0
        }
        let first = span.lowerBound
        let inside = box.rows.filter { $0.span.lowerBound == first }.map(\.leading).max() ?? 0
        return inside + box.padding.leading
    }
}

/// Lays out the parts of a sequence diagram, each marked with which it is.
///
/// Everything is placed from its top leading corner, so that where a part
/// goes does not depend on how tall the diagram is. Participants below the
/// timeline are not placed but only made room for: they follow its end.
struct SequenceLayout: Layout {
    let participants: [NodeID]
    let rows: [SequenceGeometry.Row]
    let spacing: CGFloat
    let rowSpacing: CGFloat

    /// Where the participants show.
    let shown: SequenceParticipants

    /// Whether the timeline is cut down to the room there is.
    let isCut: Bool

    /// How far down the timeline is shown from.
    let position: TimelinePosition

    /// How near an edge nothing meant to be seen is put.
    let fade: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let geometry = geometry(of: parts(subviews))
        let heads = headsHeight(in: geometry)
        let whole = geometry.timelineHeight + heads
        guard isCut, let room = proposal.height, room.isFinite else {
            return CGSize(width: geometry.width, height: whole)
        }
        // The participants always show, however little room there is.
        let height = Swift.max(Swift.min(whole, room), heads)
        return CGSize(width: geometry.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let parts = parts(subviews)
        let geometry = geometry(of: parts)
        let heads = headsHeight(in: geometry)
        let viewport = isCut ? bounds.height - heads : geometry.timelineHeight
        let top = bounds.minY + geometry.participantHeight

        func place(_ part: SequencePart, in rect: CGRect) {
            parts[part]?.place(at: rect.origin, proposal: ProposedViewSize(rect.size))
        }

        for (id, column) in zip(participants, geometry.columns) {
            // Standing on the timeline, however tall each is.
            parts[.participant(id)]?
                .place(at: CGPoint(x: bounds.minX + column, y: top), anchor: .bottom, proposal: .unspecified)
        }
        for (id, words) in geometry.words {
            place(.row(id), in: words.offsetBy(dx: bounds.minX, dy: top))
        }
        for (id, box) in geometry.boxes {
            place(.box(id), in: box.offsetBy(dx: bounds.minX, dy: top))
        }
        place(.viewport, in: CGRect(x: bounds.minX, y: top, width: geometry.width, height: viewport))
        // Told apart from where the rows are, which grow in the animation they
        // are changed in while this moves in its own.
        let fade = Swift.min(fade, viewport / 3)
        let offset = geometry.offset(at: position, viewport: viewport, fade: fade)
        let reach = geometry.reach(at: position, viewport: viewport, fade: fade)
        place(.offset, in: CGRect(x: bounds.minX, y: top + offset, width: 0, height: 0))
        place(
            .reach,
            in: CGRect(x: bounds.minX, y: top + reach.lowerBound, width: 0, height: reach.upperBound - reach.lowerBound)
        )
        place(.timeline, in: CGRect(x: bounds.minX, y: top, width: geometry.width, height: geometry.timelineHeight))
        place(.diagram, in: CGRect(x: bounds.minX, y: bounds.minY, width: geometry.width, height: geometry.timelineHeight + heads))
    }

    /// How tall the participants are, all that show one above another.
    private func headsHeight(in geometry: SequenceGeometry) -> CGFloat {
        switch shown {
        case .above: geometry.participantHeight
        case .aboveAndBelow: geometry.participantHeight * 2
        }
    }

    private func parts(_ subviews: Subviews) -> [SequencePart: LayoutSubview] {
        var parts: [SequencePart: LayoutSubview] = [:]
        for subview in subviews {
            if let part = subview[SequencePartKey.self] {
                parts[part] = subview
            }
        }
        return parts
    }

    private func geometry(of parts: [SequencePart: LayoutSubview]) -> SequenceGeometry {
        var sizes: [DrawnLineID: CGSize] = [:]
        for (part, subview) in parts {
            switch part {
            case .row(let id), .hidden(let id): sizes[id] = subview.sizeThatFits(.unspecified)
            default: break
            }
        }
        return SequenceGeometry(
            participants: participants.map { parts[.participant($0)]?.sizeThatFits(.unspecified) ?? .zero },
            rows: rows,
            sizes: sizes,
            spacing: spacing,
            rowSpacing: rowSpacing
        )
    }
}

struct SequencePartKey: LayoutValueKey {
    static let defaultValue: SequencePart? = nil
}

extension View {
    /// Has ``SequenceLayout`` place this view as `part`, and reports where it
    /// ended up.
    func sequencePart(_ part: SequencePart) -> some View {
        transformAnchorPreference(key: FigureMarksPreference.self, value: .bounds) { marks, anchor in
            marks.sequence[part] = anchor
        }
        .layoutValue(key: SequencePartKey.self, value: part)
    }
}
