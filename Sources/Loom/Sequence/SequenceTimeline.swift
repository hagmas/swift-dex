import SwiftUI

/// Draws a sequence diagram's timeline where ``SequenceLayout`` has placed it,
/// with its top at the top of the view: the phases' boxes, the lifelines over
/// them, and the messages over those.
struct SequenceTimeline: View {
    let participants: [NodeID]
    let messages: [ResolvedMessage]
    let phases: [ResolvedPhase]

    /// Where the parts of the diagram are, this frame.
    let places: [SequencePart: CGRect]

    /// How much of each line and phase has appeared.
    let appeared: [DrawnLineID: CGFloat]

    /// From where to where the lifelines go.
    let span: ClosedRange<CGFloat>

    @Environment(\.lineStyle) private var lineStyle
    @Environment(\.isStaticRendering) private var isStaticRendering

    var body: some View {
        ZStack {
            boxes
            lifelines
            arrows
        }
    }

    /// The phases' boxes, and their titles.
    private var boxes: some View {
        ForEach(phases) { phase in
            if let box = place(.box(phase.id)), let title = place(.row(phase.id)) {
                ZStack {
                    ClusterBox(style: phase.style)
                        .frame(width: box.width, height: box.height)
                        .position(x: box.midX, y: box.midY)
                    PhaseTitle(phase: phase)
                        // Moved as one: a part of it on its way out would
                        // otherwise stay behind where the title was.
                        .geometryGroup()
                        .position(x: title.midX, y: title.midY)
                }
                .opacity(shown(phase.id) * opacity(in: phase.outer + [phase.id]))
                .clipShape(inside(phase.outer))
                .transition(.identity)
            }
        }
    }

    /// The participants' lifelines, which break off at the phases' titles.
    private var lifelines: some View {
        ZStack {
            ForEach(participants, id: \.self) { id in
                if let x = middle(of: id) {
                    let line = Self.lifelineID(id)
                    LineView(
                        route: RoutedLine(
                            id: line,
                            line: 0,
                            points: [CGPoint(x: x, y: span.lowerBound), CGPoint(x: x, y: span.upperBound)],
                            arrow: .none
                        ),
                        style: lineStyle.lifeline,
                        appeared: shown(line)
                    )
                    .transition(.identity)
                }
            }
        }
        .mask {
            Except(span: span, titles: phases.compactMap(gap)).fill(style: FillStyle(eoFill: true))
        }
    }

    /// The messages' arrows, and their words.
    private var arrows: some View {
        // Drawn again every frame only while something flows, as a figure is.
        let flowing = !isStaticRendering && messages.contains { $0.style.flow != nil }

        return TimelineView(.animation(paused: !flowing)) { clock in
            let time = flowing ? clock.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                ForEach(messages) { row in
                    if let label = place(.row(row.id)),
                        let from = middle(of: row.message.from),
                        let to = middle(of: row.message.to)
                    {
                        LineView(
                            route: row.route(from: from, to: to, label: label),
                            style: row.style,
                            appeared: shown(row.id),
                            time: time
                        )
                        .opacity(opacity(in: row.outer))
                        .clipShape(inside(row.outer))
                        // Drawn in, which fading would only blur.
                        .transition(.identity)
                    }
                }
            }
        }
    }

    /// What the stand-in for a participant's lifeline goes by.
    static func lifelineID(_ id: NodeID) -> DrawnLineID {
        DrawnLineID(key: LineKey(route: [id], name: .id("lifeline")), occurrence: 0)
    }

    /// Where a part is, from the top of the timeline.
    private func place(_ part: SequencePart) -> CGRect? {
        let whole = places[.timeline] ?? .zero
        return places[part]?.offsetBy(dx: -whole.minX, dy: -whole.minY)
    }

    private func middle(of participant: NodeID) -> CGFloat? {
        place(.participant(participant))?.midX
    }

    private func shown(_ id: DrawnLineID) -> CGFloat {
        appeared[id] ?? 1
    }

    /// Where the lifelines break off for a phase's title, opening as it
    /// appears.
    private func gap(_ phase: ResolvedPhase) -> CGRect? {
        place(.row(phase.id)).map { title in
            let height = (title.height + 8) * Swift.min(Swift.max(shown(phase.id), 0), 1)
            return CGRect(x: title.minX - 6, y: title.midY - height / 2, width: title.width + 12, height: height)
        }
    }

    /// The boxes of the phases a row is in, which it is drawn inside and never
    /// past, as a cluster's elements are: it is where it ends up at once, while
    /// the boxes grow towards it.
    private func inside(_ outer: [DrawnLineID]) -> Within {
        let boxes = outer.compactMap { place(.box($0)) }
        return Within(bounds: boxes.dropFirst().reduce(boxes.first) { $0?.intersection($1) })
    }

    /// How much of what is in these phases shows through.
    private func opacity(in outer: [DrawnLineID]) -> Double {
        phases.reduce(1) { outer.contains($1.id) ? $0 * $1.phase.opacity : $0 }
    }
}

/// A phase's title, as its style sets it.
struct PhaseTitle: View {
    let phase: ResolvedPhase

    var body: some View {
        phase.phase.title()
            .font(.system(size: phase.style.titleSize, weight: phase.style.titleWeight))
            .foregroundStyle(phase.style.titleColor)
            .fixedSize()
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
    /// From where to where there are lifelines.
    let span: ClosedRange<CGFloat>
    let titles: [CGRect]

    func path(in rect: CGRect) -> Path {
        Path { path in
            // Well past the edges, which lifelines are drawn up to.
            path.addRect(
                CGRect(x: rect.minX, y: span.lowerBound, width: rect.width, height: span.upperBound - span.lowerBound)
                    .insetBy(dx: -100, dy: -100)
            )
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
