import SwiftUI

/// How a ``Node`` is framed, and how the text in it is set.
///
/// The frame — outline, fill, padding, widths — is drawn by the figure around
/// whatever a node shows, and the text settings are passed to the node's
/// content, so a style applies alike to a ``TextNode`` and to a node of your
/// own.
///
/// A style decides everything about a node's appearance at once. Styles do not
/// combine: the one nearest the node wins outright, and whatever it leaves out
/// comes from its own defaults, never from a style further out.
///
/// ```swift
/// extension NodeStyle {
///     static let classType = NodeStyle(fill: .blue.opacity(0.12), stroke: .blue)
///     static let structType = NodeStyle(fill: .orange.opacity(0.12), stroke: .orange)
/// }
///
/// Row {
///     TextNode(.user, title: "User").nodeStyle(.classType)
///     TextNode(.point, title: "Point").nodeStyle(.structType)
/// }
/// ```
///
/// Applied to a ``FigureView`` a style is the figure's own; applied to a
/// ``Row`` or ``Column`` it covers everything inside; applied to a node it
/// covers that node alone. Given a closure rather than a style, it changes the
/// style around it instead: `.nodeStyle { $0.fill = .orange }`.
///
/// Every number is in points, and drawn as it is. A figure shown larger — on
/// a slide, say — is given a style with larger numbers, made for where it is
/// shown.
///
/// Colours are fixed rather than following the system's appearance. A figure
/// is content, not interface, and should look the same wherever it is shown.
public struct NodeStyle: Sendable {
    /// The outline the node is framed in.
    public var shape: NodeShape

    /// What the node is filled with: a colour, or any other shape style, such
    /// as a gradient or one of your own.
    public var fill: any ShapeStyle & Sendable

    /// The colour of the node's outline.
    public var stroke: Color

    /// The thickness of the node's outline.
    public var strokeWidth: CGFloat

    /// The colour of the node's text.
    public var textColor: Color

    /// The point size of the node's text.
    public var fontSize: CGFloat

    /// The weight of the node's text.
    public var fontWeight: Font.Weight

    /// How the lines of a title that wraps line up with each other, and where
    /// a title narrower than the node sits within it.
    public var textAlignment: TextAlignment

    /// The space between the title and the outline.
    public var padding: EdgeInsets

    /// The width a node will not shrink below.
    ///
    /// Ragged node widths are the first thing that makes a figure look untidy,
    /// so the default is a width rather than none. It is also how wide an
    /// ``Empty`` is unless told otherwise, so a hole lines up with the nodes
    /// around it.
    ///
    /// A circle's is its diameter, so a circle grows taller with it and stays
    /// round.
    public var minWidth: CGFloat

    /// The width a node will not grow beyond, or `nil` for no limit.
    ///
    /// A title too long to fit wraps, and the node grows taller instead.
    public var maxWidth: CGFloat?

    /// Creates a style.
    public init(
        shape: NodeShape = .roundedRectangle(cornerRadius: 12),
        fill: some ShapeStyle & Sendable = Color.white,
        stroke: Color = .black,
        strokeWidth: CGFloat = 1.5,
        textColor: Color = .black,
        fontSize: CGFloat = 18,
        fontWeight: Font.Weight = .regular,
        textAlignment: TextAlignment = .center,
        padding: EdgeInsets = EdgeInsets(top: 16, leading: 22, bottom: 16, trailing: 22),
        minWidth: CGFloat = 200,
        maxWidth: CGFloat? = nil
    ) {
        self.shape = shape
        self.fill = fill
        self.stroke = stroke
        self.strokeWidth = strokeWidth
        self.textColor = textColor
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.textAlignment = textAlignment
        self.padding = padding
        self.minWidth = minWidth
        self.maxWidth = maxWidth
    }

    /// The style a node has when nothing says otherwise.
    public static let standard = NodeStyle()

    /// This style with some of it changed.
    ///
    /// Styles do not combine, so a style that should share most of another's
    /// look is made from it:
    ///
    /// ```swift
    /// extension NodeStyle {
    ///     static let brand = NodeStyle(fill: .indigo.opacity(0.1), stroke: .indigo)
    ///     static let state = NodeStyle.brand.with { $0.shape = .circle }
    /// }
    /// ```
    public func with(_ change: (inout NodeStyle) -> Void) -> NodeStyle {
        var style = self
        change(&style)
        return style
    }
}

extension EnvironmentValues {
    @Entry var nodeStyle: NodeStyle = .standard
}

public extension View {
    /// Sets the style of every node in this view — for a ``FigureView``, every
    /// node in the figure that does not have a style of its own.
    func nodeStyle(_ style: NodeStyle) -> some View {
        environment(\.nodeStyle, style)
    }
}

public extension FigureElement {
    /// Sets the style of every node in this element that does not have a style
    /// of its own.
    func nodeStyle(_ style: NodeStyle) -> NodeStyled<Self> {
        NodeStyled(self) { $0 = style }
    }

    /// Changes the style around this element for every node in it that does not
    /// have a style of its own, and leaves the rest of it.
    ///
    /// ```swift
    /// TextNode(.bank, title: "Bank").nodeStyle { $0.fill = .orange }
    /// ```
    func nodeStyle(_ restyle: @escaping @Sendable (inout NodeStyle) -> Void) -> NodeStyled<Self> {
        NodeStyled(self, restyle: restyle)
    }
}

/// An element whose nodes have been given a style.
///
/// It adds nothing to the arrangement's shape: a styled row is still the same
/// row, in the same place. A styled node is still a node's content too, so it
/// can be a participant of a ``SequenceDiagram``.
public struct NodeStyled<Wrapped: FigureElement>: FigureElement {
    private let wrapped: Wrapped

    /// Makes the style around the element the element's own.
    private let change: @Sendable (inout NodeStyle) -> Void

    init(_ wrapped: Wrapped, restyle: @escaping @Sendable (inout NodeStyle) -> Void) {
        self.wrapped = wrapped
        self.change = restyle
    }

    /// The element, with the style in its environment.
    public var elementBody: some View {
        wrapped.elementBody
            .transformEnvironment(\.nodeStyle, transform: change)
    }

    /// The element's placements, unchanged.
    public var placements: [Placement] {
        wrapped.placements
    }
}

extension NodeStyled: NodeContent where Wrapped: NodeContent {
    /// The node's identity.
    public var id: NodeID {
        wrapped.id
    }

    /// The node's content, which its style is not in: the frame drawn around it
    /// is what takes the style.
    public var body: some View {
        wrapped.body
    }
}

/// Content with a style of its own, for whoever draws a frame around it.
protocol StyledContent {
    /// Makes the style around the content the content's own.
    func restyle(_ style: inout NodeStyle)
}

extension NodeStyled: StyledContent {
    func restyle(_ style: inout NodeStyle) {
        change(&style)
        // The nearest the node has the last word.
        (wrapped as? any StyledContent)?.restyle(&style)
    }
}
