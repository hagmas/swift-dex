import SwiftUI

/// One of the parts a sequence diagram is laid out from.
enum SequencePart: Hashable {
    /// A participant, above the timeline.
    case participant(NodeID)

    /// A row of the timeline: where its words go.
    case row(DrawnLineID)

    /// As much of the timeline as there is room for.
    case viewport

    /// The whole timeline, were there room for it.
    case timeline

    /// The whole diagram, were there room for it.
    case diagram
}

/// Where everything in a sequence diagram goes, worked out from how big its
/// participants and words are.
///
/// Measured from the diagram's top leading corner, with the timeline at its
/// full height.
struct SequenceGeometry {
    /// A row to place: between which two columns it runs, and its words.
    struct Row {
        var from: Int
        var to: Int
        var label: CGSize

        /// How far the words stand off the arrow.
        var labelPadding: CGFloat

        /// How much of the arrow has to show either side of the words.
        var clearance: CGFloat

        /// How far the arrow goes out, and how far down it comes back, when it
        /// is to whoever it is from.
        var loop: CGSize
    }

    /// The middle of each participant, across.
    private(set) var columns: [CGFloat] = []

    /// Where each row's words go, measured from the top of the timeline.
    private(set) var labels: [CGRect] = []

    private(set) var width: CGFloat = 0
    private(set) var timelineHeight: CGFloat = 0

    /// How tall the participants are, above the timeline and below it alike.
    private(set) var participantHeight: CGFloat = 0

    var height: CGFloat {
        timelineHeight + participantHeight * 2
    }

    /// - Parameters:
    ///   - participants: How big each participant is.
    ///   - rows: The rows, from first to last, with how big their words are.
    ///   - spacing: The least space between two participants.
    ///   - rowSpacing: The space between one row and the next.
    init(participants: [CGSize], rows: [Row], spacing: CGFloat, rowSpacing: CGFloat) {
        let widths = participants.map(\.width)
        participantHeight = participants.map(\.height).max() ?? 0

        // Each column as near the last as it can be, once clear of it and of
        // the words between it and any column before.
        for index in widths.indices {
            var x = widths[index] / 2
            if index > 0 {
                x = columns[index - 1] + widths[index - 1] / 2 + spacing + widths[index] / 2
            }
            for row in rows {
                if row.from == row.to {
                    if row.from == index - 1 {
                        x = Swift.max(x, columns[index - 1] + row.reach + row.clearance)
                    }
                }
                else if Swift.max(row.from, row.to) == index {
                    x = Swift.max(x, columns[Swift.min(row.from, row.to)] + row.label.width + row.clearance * 2)
                }
            }
            columns.append(x)
        }

        width = zip(columns, widths).map { $0 + $1 / 2 }.max() ?? 0
        var y = rowSpacing
        for row in rows {
            let size = row.label
            if row.from == row.to {
                let height = Swift.max(size.height, row.loop.height)
                labels.append(
                    CGRect(
                        x: columns[row.from] + row.loop.width + row.labelPadding,
                        y: y + (height - size.height) / 2,
                        width: size.width,
                        height: size.height
                    )
                )
                // Past the last participant, a loop is all that says how far
                // the diagram goes.
                width = Swift.max(width, columns[row.from] + row.reach)
                y += height
            }
            else {
                let middle = (columns[row.from] + columns[row.to]) / 2
                labels.append(CGRect(x: middle - size.width / 2, y: y, width: size.width, height: size.height))
                y += size.height + row.labelPadding
            }
            y += rowSpacing
        }
        // Between two arrows are the words of the second as well as the space.
        // After the last there are no words, and the space alone would leave
        // it crowded against the participants below.
        timelineHeight = rows.isEmpty ? y : y + rowSpacing
    }
}

private extension SequenceGeometry.Row {
    /// How far a loop and its words go out from the lifeline.
    var reach: CGFloat {
        loop.width + labelPadding + label.width
    }
}

/// Lays out the parts of a sequence diagram, each marked with which it is.
///
/// Everything is placed from its top leading corner, so that where a part
/// goes does not depend on how tall the diagram is. The participants below the
/// timeline are not placed but only made room for: they follow its end.
struct SequenceLayout: Layout {
    /// What a row needs to be placed but for its words' size.
    struct RowShape {
        let id: DrawnLineID
        let row: SequenceGeometry.Row
    }

    let participants: [NodeID]
    let rows: [RowShape]
    let spacing: CGFloat
    let rowSpacing: CGFloat

    /// Whether the timeline is cut down to the room there is.
    let isCut: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let geometry = geometry(of: parts(subviews))
        guard isCut, let room = proposal.height, room.isFinite else {
            return CGSize(width: geometry.width, height: geometry.height)
        }
        // The participants always show, however little room there is.
        let height = Swift.max(Swift.min(geometry.height, room), geometry.participantHeight * 2)
        return CGSize(width: geometry.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let parts = parts(subviews)
        let geometry = geometry(of: parts)
        let shown = isCut ? bounds.height - geometry.participantHeight * 2 : geometry.timelineHeight
        let top = bounds.minY + geometry.participantHeight

        func place(_ part: SequencePart, in rect: CGRect) {
            parts[part]?.place(at: rect.origin, proposal: ProposedViewSize(rect.size))
        }

        for (id, column) in zip(participants, geometry.columns) {
            // Standing on the timeline, however tall each is.
            parts[.participant(id)]?
                .place(at: CGPoint(x: bounds.minX + column, y: top), anchor: .bottom, proposal: .unspecified)
        }
        for (row, label) in zip(rows, geometry.labels) {
            place(.row(row.id), in: label.offsetBy(dx: bounds.minX, dy: top))
        }
        place(.viewport, in: CGRect(x: bounds.minX, y: top, width: geometry.width, height: shown))
        place(.timeline, in: CGRect(x: bounds.minX, y: top, width: geometry.width, height: geometry.timelineHeight))
        place(.diagram, in: CGRect(x: bounds.minX, y: bounds.minY, width: geometry.width, height: geometry.height))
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
        func size(_ part: SequencePart) -> CGSize {
            parts[part]?.sizeThatFits(.unspecified) ?? .zero
        }
        return SequenceGeometry(
            participants: participants.map { size(.participant($0)) },
            rows: rows.map { shape in
                var row = shape.row
                row.label = size(.row(shape.id))
                return row
            },
            spacing: spacing,
            rowSpacing: rowSpacing
        )
    }
}

private struct SequencePartKey: LayoutValueKey {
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
