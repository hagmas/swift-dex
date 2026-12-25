/// Where in a deck a presentation is, for a deck's `background(at:)`.
public struct DeckPosition: Equatable, Sendable {
    /// The slide's place in the deck, from 0.
    public let slideNumber: Int

    /// How many slides the deck has.
    public let slideCount: Int

    /// How far through the deck the slide is: 0 on the first, 1 on the last.
    ///
    /// Drawn from this rather than from `slideNumber`, a background keeps its
    /// course when slides are added or taken out.
    public var progress: Double {
        slideCount > 1 ? Double(slideNumber) / Double(slideCount - 1) : 0
    }

    /// Makes the position of a slide.
    ///
    /// - Parameters:
    ///   - slideNumber: The slide's place in the deck, from 0.
    ///   - slideCount: How many slides the deck has.
    public init(slideNumber: Int, slideCount: Int) {
        self.slideNumber = slideNumber
        self.slideCount = slideCount
    }
}
