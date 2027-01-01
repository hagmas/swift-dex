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
