import AppKit
import SwiftUI

/// How far down a timeline there is no room for all of is shown from.
///
/// Said in what is to show, which ``SequenceLayout`` turns into a distance, so
/// that moving there is animated as anything else that is laid out is.
struct TimelinePosition: Equatable {
    struct Target: Equatable {
        let row: DrawnLineID

        /// Which part of the row goes to the same part of the viewport, from
        /// `0`, the top, to `1`.
        let anchor: CGFloat
    }

    /// What it was last told to show.
    var target: Target?

    /// How far down it is held instead, by a hand or for want of a target.
    var held: CGFloat? = 0
}

extension SequenceGeometry {
    /// How far down the timeline is shown from, through a `viewport` as tall,
    /// where nothing meant to be seen is put within `fade` of its edges.
    func offset(at position: TimelinePosition, viewport: CGFloat, fade: CGFloat) -> CGFloat {
        if position.held == nil, let target = position.target, let offset = offset(of: target, viewport: viewport, fade: fade) {
            return offset
        }
        return (position.held ?? 0).clamped(to: reach(at: position, viewport: viewport, fade: fade))
    }

    /// Everywhere a hand can move the timeline: from its top to its end, and
    /// past them if that is where its target is.
    func reach(at position: TimelinePosition, viewport: CGFloat, fade: CGFloat) -> ClosedRange<CGFloat> {
        let end = Swift.max(timelineHeight - viewport, 0)
        let target = position.target.flatMap { offset(of: $0, viewport: viewport, fade: fade) } ?? 0
        return Swift.min(target, 0)...Swift.max(target, end)
    }

    /// Where the timeline is shown from for `target` to be where it is to, past
    /// either end if need be.
    private func offset(of target: TimelinePosition.Target, viewport: CGFloat, fade: CGFloat) -> CGFloat? {
        guard let row = extents[target.row] else {
            return nil
        }
        let end = timelineHeight - viewport
        guard end > 0.5 else {
            return 0
        }
        func aligned(clear: CGFloat) -> CGFloat {
            let top = row.lowerBound - clear
            let height = row.upperBound + clear - top
            return top + (height - viewport) * target.anchor
        }
        // Nothing fades at an end, so there is nothing to keep clear of there.
        let exact = aligned(clear: 0)
        return aligned(clear: fade).clamped(to: Swift.min(exact, 0)...Swift.max(exact, end))
    }
}

extension CGFloat {
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

/// Keeps track of where a timeline is shown from: what the diagram last had it
/// move to, or where a hand has moved it since.
///
/// A reference, as ``LinePhaseTracker`` is, for a change to the diagram to move
/// the timeline as it is made, and so in the animation it is made in.
@MainActor
final class TimelineTracker {
    private(set) var position = TimelinePosition()

    /// How far down it is shown from, this frame.
    var offset: CGFloat = 0

    private var target: TimelinePosition.Target?

    /// Notes what the diagram has it show now, and moves there if that is new.
    func note(_ new: TimelinePosition.Target?) {
        guard new != target else {
            return
        }
        target = new
        position = TimelinePosition(target: new ?? position.target, held: new == nil ? offset : nil)
    }

    /// Moves by a hand's `distance`, no further than `reach`.
    func scroll(by distance: CGFloat, within reach: ClosedRange<CGFloat>) {
        position.held = (offset + distance).clamped(to: reach)
    }
}

/// Shows a timeline through its viewport, fading out at an edge there is more
/// past, and takes the scrolling done over it.
struct SequenceScrolling: ViewModifier {
    /// How far down it is shown from, this frame.
    let offset: CGFloat

    /// How tall the whole timeline is.
    let height: CGFloat
    let viewport: CGSize

    /// How far in from an edge the fading reaches.
    let reach: CGFloat

    /// Scrolls by so many points, down if more than none.
    let scroll: (CGFloat) -> Void

    @Environment(\.timelineProbe) private var probe

    func body(content: Content) -> some View {
        content
            .offset(y: -offset)
            .frame(width: viewport.width, height: viewport.height, alignment: .top)
            .mask { mask }
            // What a mask hides could still be clicked.
            .contentShape(Rectangle())
            .modifier(HandScrolling(isEnabled: height > viewport.height + 0.5, height: viewport.height, scroll: scroll))
            .onChange(of: [offset, height, viewport.height], initial: true) {
                probe?.offset = offset
                probe?.offsets.append(offset)
                probe?.height = height
                probe?.viewport = viewport.height
                probe?.scroll = scroll
            }
    }

    /// Clear at an edge there is more past, the clearer the more there is.
    private var mask: some View {
        func edge(_ more: CGFloat, from start: UnitPoint, to end: UnitPoint) -> some View {
            let hidden = reach > 0 ? Swift.min(Swift.max(more / reach, 0), 1) : 0
            return LinearGradient(colors: [.black.opacity(1 - hidden), .black], startPoint: start, endPoint: end)
                .frame(height: reach)
                // Nothing to hide, and an outline may reach past.
                .padding(start == .top ? .top : .bottom, hidden > 0 ? 0 : -reach)
        }

        return VStack(spacing: 0) {
            edge(offset, from: .top, to: .bottom)
            Rectangle()
            edge(height - viewport.height - offset, from: .bottom, to: .top)
        }
        .padding(.horizontal, -reach)
    }
}

/// Takes the scrolling done over a view, in place of a scroll view: one goes no
/// further than what is in it, and is left out of images.
///
/// The events are taken with a local monitor, of which the one added first
/// hears an event first. Whoever listens for scrolling around a diagram has to
/// do so after it for the diagram to be scrolled.
private struct HandScrolling: ViewModifier {
    let isEnabled: Bool

    /// How tall the view is, in its own points.
    let height: CGFloat

    /// Scrolls by so many of the view's points, down if more than none.
    let scroll: (CGFloat) -> Void

    @State private var hand = ScrollingHand()

    func body(content: Content) -> some View {
        let _ = update()
        content
            .onContinuousHover { phase in
                switch phase {
                case .active: hand.isOver = true
                case .ended: hand.isOver = false
                }
            }
            // A slide is drawn smaller or larger than its points.
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).height
            } action: {
                hand.drawnHeight = $0
            }
            .onAppear { hand.listen() }
            .onDisappear { hand.stop() }
    }

    private func update() {
        hand.isEnabled = isEnabled
        hand.height = height
        hand.scroll = scroll
    }
}

/// What a scroll event is answered from: how things are as it comes, rather
/// than as the monitor was added.
@MainActor
final class ScrollingHand {
    var isOver = false
    var isEnabled = false
    var height: CGFloat = 0
    var drawnHeight: CGFloat = 0
    var scroll: (CGFloat) -> Void = { _ in }

    private var monitor: Any?

    func listen() {
        guard monitor == nil else {
            return
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.takes(event) == true ? nil : event
        }
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
    }

    // One drawn into an image appears and is never told that it disappears.
    isolated deinit {
        stop()
    }

    private func takes(_ event: NSEvent) -> Bool {
        guard isOver, isEnabled, height > 0, drawnHeight > 0,
            // Sideways is for whatever is around it.
            abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX)
        else {
            return false
        }
        // A mouse's wheel scrolls by lines, a trackpad by points.
        let points: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
        scroll(-event.scrollingDeltaY * points * height / drawnHeight)
        return true
    }
}

/// What a test sees of a timeline, and scrolls it with.
@MainActor
final class TimelineProbe {
    var offset: CGFloat = 0
    var height: CGFloat = 0
    var viewport: CGFloat = 0

    /// Every place it has been shown from.
    var offsets: [CGFloat] = []
    var scroll: (CGFloat) -> Void = { _ in }
}

extension EnvironmentValues {
    @Entry var timelineProbe: TimelineProbe?
}
