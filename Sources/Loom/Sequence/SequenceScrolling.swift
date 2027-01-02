import AppKit
import SwiftUI

/// How far down a timeline there is no room for all of is shown from.
///
/// Said in what is to show, which ``SequenceLayout`` turns into a distance, so
/// that moving there is animated as anything else that is laid out is.
enum TimelinePosition: Equatable {
    /// From what is focused on, or else from the top.
    case start

    /// From where a hand has left it, which can be past the end if it was there
    /// when it was taken hold of.
    case at(CGFloat, isPastEnd: Bool)

    /// To the end, however far the timeline grows.
    case end

    /// With these phases in the middle, or from `start` if none of them shows
    /// any more.
    case centering(Set<DrawnLineID>, from: CGFloat)

    /// From `start`, but for as far as it takes for these phases to show.
    case revealing(Set<DrawnLineID>, from: CGFloat)
}

extension SequenceGeometry {
    /// How far down the timeline is shown from, through a `viewport` as tall,
    /// where nothing meant to be seen is put within `fade` of its edges.
    func offset(at position: TimelinePosition, focused: Set<DrawnLineID>, viewport: CGFloat, fade: CGFloat) -> CGFloat {
        let end = timelineHeight - viewport
        guard end > 0.5 else {
            return 0
        }
        func box(_ phases: Set<DrawnLineID>) -> CGRect? {
            let boxes = phases.compactMap { self.boxes[$0] }
            return boxes.dropFirst().reduce(boxes.first) { $0?.union($1) }?.insetBy(dx: 0, dy: -fade)
        }
        switch position {
        case .start:
            return focused.isEmpty ? 0 : offset(at: .centering(focused, from: 0), focused: focused, viewport: viewport, fade: fade)
        case .at(let offset, let isPastEnd):
            return isPastEnd ? offset : Swift.min(offset, end)
        case .end:
            return end
        case .centering(let phases, let start):
            guard let box = box(phases) else {
                return Swift.min(start, end)
            }
            // Past the end if need be, for the last to get there too.
            return Swift.max(Swift.min(box.midY - viewport / 2, box.minY), 0)
        case .revealing(let phases, let start):
            guard let box = box(phases) else {
                return Swift.min(start, end)
            }
            return Swift.min(Swift.max(Swift.min(Swift.max(start, box.maxY - viewport), box.minY), 0), end)
        }
    }
}

/// Shows a timeline through its viewport, fading out at an edge there is more
/// past, and moves it: as the diagram changes, and by hand.
struct SequenceScrolling: ViewModifier {
    @Binding var position: TimelinePosition

    /// How far down it is shown from, this frame.
    let offset: CGFloat

    /// How tall the whole timeline is.
    let height: CGFloat
    let viewport: CGSize

    /// How far in from an edge the fading reaches.
    let reach: CGFloat
    let rows: Rows

    @Environment(\.timelineProbe) private var probe

    /// What has the timeline move as it changes.
    struct Rows: Equatable {
        let last: DrawnLineID?
        let count: Int
        let expanded: Set<DrawnLineID>
        let focused: Set<DrawnLineID>
    }

    func body(content: Content) -> some View {
        content
            .offset(y: -offset)
            .frame(width: viewport.width, height: viewport.height, alignment: .top)
            .mask { mask }
            // What a mask hides could still be clicked.
            .contentShape(Rectangle())
            .modifier(HandScrolling(isEnabled: height > viewport.height + 0.5, height: viewport.height, scroll: scroll))
            .onChange(of: rows) { old, new in
                if let next = next(from: old, to: new) {
                    withAnimation(.smooth(duration: 0.6)) {
                        position = next
                    }
                }
            }
            .onAppear {
                // There already. It is to stay once the focus is taken away.
                if position == .start, !rows.focused.isEmpty {
                    position = .centering(rows.focused, from: offset)
                }
            }
            .onChange(of: [offset, height, viewport.height], initial: true) {
                probe?.offset = offset
                probe?.offsets.append(offset)
                probe?.height = height
                probe?.viewport = viewport.height
                probe?.scroll = scroll
            }
    }

    /// Where to move to as the rows change, or `nil` to stay.
    private func next(from old: Rows, to new: Rows) -> TimelinePosition? {
        let isAddedTo = new.count > old.count && new.last != old.last
        let opened = new.expanded.subtracting(old.expanded)
        if new.focused != old.focused, !new.focused.isEmpty {
            return .centering(new.focused, from: offset)
        }
        if isAddedTo {
            return .end
        }
        if !opened.isEmpty {
            return .revealing(opened, from: offset)
        }
        // Past the end, there may be nothing left to see of a shorter one.
        if case .at(_, isPastEnd: true) = position, new.count < old.count || new.expanded != old.expanded {
            return .end
        }
        return nil
    }

    private func scroll(by distance: CGFloat) {
        // Not past the end, unless it is there already.
        let end = height - viewport.height
        let next = Swift.min(Swift.max(offset + distance, 0), Swift.max(end, offset))
        position = .at(next, isPastEnd: next > end + 0.5)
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
