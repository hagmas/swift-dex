import SwiftDex
import SwiftUI

/// The slide after the one the talk is on, as its thumbnail: what the next
/// click brings once the clicks of this slide are spent.
struct NextSlidePane<D: Deck>: View {
    let controller: DeckController<D>

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Next")
                .font(.caption)
                .foregroundStyle(.secondary)
            let next = controller.slideNumber + 1
            Group {
                if next < controller.slideCount, let image = controller.thumbnails[next] {
                    Image(nsImage: image)
                        .resizable()
                }
                else {
                    ZStack {
                        Color.gray.opacity(0.15)
                        Text(next < controller.slideCount ? "" : "Last slide")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .aspectRatio(D.deckStyle.slideSize, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }
}

/// How long the talk has been going, and the time of day.
///
/// Clicking the time taken starts the clock again, to time a rehearsal afresh
/// part way through.
struct ClockPane: View {
    @Binding var startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 2) {
                Button {
                    startedAt = .now
                } label: {
                    Text(Self.elapsed(from: startedAt, to: context.date))
                        .font(.system(size: 34, weight: .medium))
                        .monospacedDigit()
                }
                .buttonStyle(.plain)
                .help("Start the clock again")
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.title3)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The time between two dates as minutes and seconds, or hours, minutes
    /// and seconds once it reaches an hour.
    static func elapsed(from start: Date, to end: Date) -> String {
        let seconds = max(0, Int(end.timeIntervalSince(start)))
        let (h, m, s) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }
}
