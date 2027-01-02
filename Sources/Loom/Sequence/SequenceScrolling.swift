import SwiftUI

extension EnvironmentValues {
    /// How much of the timeline shows, from the top of it, or `nil` if all of
    /// it does.
    @Entry fileprivate var shownTimeline: ClosedRange<CGFloat>?
}

/// Has a view in the timeline take clicks only while the part of it at `y`
/// shows: a mask hides what is scrolled away, but leaves it to be clicked,
/// behind the participants.
struct HitWhereShown: ViewModifier {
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
struct SequenceScrolling: ViewModifier {
    /// How tall the whole timeline is.
    let height: CGFloat

    let viewport: CGSize

    /// How far in from an edge the fading reaches, at most.
    let fade: CGFloat

    /// The last row, and how many there are.
    let last: DrawnLineID?
    let count: Int

    /// The boxes of the expanded phases, in the timeline.
    let expanded: [DrawnLineID: CGRect]

    /// How far down the timeline is scrolled.
    @State private var scrolled: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)

    /// Whether to keep to the end of the timeline as it grows: from when a row
    /// is added there until someone scrolls.
    @State private var isFollowing = false

    /// The phases that have just expanded, which the timeline moves to show,
    /// until someone scrolls.
    @State private var revealed: Set<DrawnLineID> = []

    /// How far down the timeline was scrolled as they expanded.
    @State private var start: CGFloat = 0

    /// How many times the timeline has set off to show a phase.
    @State private var reveals = 0

    /// How many times it has got there, which is animated to ``reveals`` for it
    /// to move there rather than jump.
    @State private var arrivals = 0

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
                        revealed = []
                    }
                }
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y + $0.contentInsets.top
                } action: { _, offset in
                    scrolled = offset
                }
                .allowsHitTesting(isCut)
                // Every frame, both on the way there and while the phase grows.
                .modifier(
                    Revealing(offset: revealingOffset, progress: CGFloat(arrivals), end: CGFloat(reveals), start: start) {
                        position.scrollTo(y: $0)
                    }
                )
            }
            .onChange(of: Rows(last: last, count: count, expanded: Set(expanded.keys))) { old, new in
                let isAddedTo = new.count > old.count && new.last != old.last
                revealed = isAddedTo ? [] : new.expanded.subtracting(old.expanded)
                if !revealed.isEmpty {
                    isFollowing = false
                    start = scrolled
                    // Not in the animation: what is in one comes an update
                    // later, and until then it would be there already.
                    reveals += 1
                    withAnimation(.smooth(duration: 0.6)) {
                        arrivals = reveals
                    }
                }
                else if isAddedTo || new.count != old.count || new.last != old.last {
                    isFollowing = isAddedTo
                }
                follow(to: height)
            }
            // Every frame, while the timeline grows in an animation.
            .onChange(of: height) { _, height in
                follow(to: height)
            }
    }

    /// How far down to scroll for the phases that have just expanded to show,
    /// clear of where the timeline fades out: no further than it takes, and to
    /// the start of what there is no room for all of.
    private var revealingOffset: CGFloat? {
        let boxes = revealed.compactMap { expanded[$0] }
        guard let first = boxes.first else {
            return nil
        }
        let box = boxes.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: 0, dy: -reach)
        let offset = Swift.min(Swift.max(start, box.maxY - viewport.height), box.minY)
        let held = Swift.min(Swift.max(offset, 0), Swift.max(height - viewport.height, 0))
        // Where it is already, scrolling is not to be meddled with.
        return abs(held - start) < 0.5 ? nil : held
    }

    private struct Rows: Equatable {
        let last: DrawnLineID?
        let count: Int
        let expanded: Set<DrawnLineID>
    }

    private func follow(to height: CGFloat) {
        if isFollowing, height > viewport.height {
            position.scrollTo(y: height - viewport.height)
        }
    }

    /// How far in from an edge the fading reaches.
    private var reach: CGFloat {
        Swift.min(fade, viewport.height / 3)
    }

    /// Clear at an edge there is more past, the clearer the more there is.
    private func mask(above: CGFloat, below: CGFloat) -> some View {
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

/// Scrolls from `start` to `offset`, which may move on the way there, as
/// `progress` is animated to `end`.
private struct Revealing: ViewModifier, Animatable {
    /// Where to scroll to, or `nil` to leave the scrolling as it is.
    let offset: CGFloat?

    /// One short of `end` at the start.
    var progress: CGFloat
    let end: CGFloat
    let start: CGFloat
    let scroll: (CGFloat) -> Void

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let done = Swift.min(Swift.max(1 - (end - progress), 0), 1)
        content.onChange(of: offset.map { start + ($0 - start) * done }) { _, offset in
            if let offset {
                scroll(offset)
            }
        }
    }
}
