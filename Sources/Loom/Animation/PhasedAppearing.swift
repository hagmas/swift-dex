import SwiftUI

/// Runs the phases a figure or a sequence diagram appears in, if it is asked
/// to appear in any: around all of it, its lines waiting for `finished` to
/// reach the phase `tracker` has them wait for.
struct PhasedAppearing: ViewModifier {
    let tracker: LinePhaseTracker

    /// How many nodes' phases have finished.
    @Binding var finished: Int

    @Environment(\.figureAnimation) private var figureAnimation

    func body(content: Content) -> some View {
        content
            .transaction { transaction in
                runPhases(in: &transaction)
            }
            // Lines asked to start before the nodes settle start once the
            // appearing nodes have come far enough.
            .onPreferenceChange(ElementAppearPreference.self) { slowest in
                guard let from = figureAnimation?.linesFrom, slowest >= from, let early = tracker.takeEarly() else {
                    return
                }
                withAnimation(early.animation) {
                    finished = Swift.max(finished, early.phase)
                }
            }
            // A figure that first appears has nothing to wait for, and no
            // change for the lines it starts with to have appeared in.
            .onAppear {
                if let phase = tracker.takeUnannounced() {
                    finished = Swift.max(finished, phase)
                }
            }
    }

    /// Runs the nodes' phase in the change being made, and has the lines'
    /// phase follow it.
    ///
    /// The nodes' phase, when it has an animation of its own, replaces the one
    /// the figure was changed in. The lines wait for the end of that animation
    /// — over the whole figure, since that is where the nodes are moving — and
    /// it can only be waited for from here: a completion added further in
    /// waits only for what animates further in.
    private func runPhases(in transaction: inout Transaction) {
        guard let figureAnimation else {
            return
        }
        let animated = transaction.animation != nil
        if let nodes = figureAnimation.nodes, animated {
            transaction.animation = nodes
        }
        guard let phase = tracker.takeUnannounced() else {
            return
        }

        let finish = $finished
        guard animated else {
            // Not animated, so there is nothing to wait for. Not now, though:
            // the change is still being made.
            Task { @MainActor in finish.wrappedValue = Swift.max(finish.wrappedValue, phase) }
            return
        }
        let lines = figureAnimation.lines ?? transaction.animation
        // Settling is still the fallback for lines asked to start early: a
        // change that brings in no node has nothing to measure.
        if figureAnimation.linesFrom != nil {
            tracker.showEarly(phase, in: lines)
        }
        transaction.addAnimationCompletion {
            withAnimation(lines) {
                finish.wrappedValue = Swift.max(finish.wrappedValue, phase)
            }
        }
    }
}
