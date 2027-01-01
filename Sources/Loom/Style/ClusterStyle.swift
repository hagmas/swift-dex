import SwiftUI

/// How a ``Cluster`` is boxed, and how its title is set.
///
/// A style of its own rather than a ``NodeStyle``, so that styling a cluster
/// leaves the nodes in it as they were: a cluster is not a node, and has no
/// widths or text alignment to speak of.
///
/// ```swift
/// extension ClusterStyle {
///     static let vpc = ClusterStyle.standard.with {
///         $0.stroke = .orange
///         $0.dash = [6, 4]
///     }
/// }
///
/// Cluster(.vpc, title: "VPC") { … }
///     .clusterStyle(.vpc)
/// ```
///
/// Given a closure rather than a style, `clusterStyle` changes the style around
/// the cluster instead: `.clusterStyle { $0.stroke = .orange }`.
///
/// As with ``NodeStyle``, styles do not combine, the numbers are points drawn
/// as they are, and the colours are fixed.
public struct ClusterStyle: Sendable {
    /// What the box is filled with: a colour, or any other shape style, such as
    /// a gradient or one of your own.
    public var fill: any ShapeStyle & Sendable

    /// The colour of the box's outline.
    public var stroke: Color

    /// The thickness of the box's outline.
    public var strokeWidth: CGFloat

    /// The dash pattern of the box's outline, or empty for a solid one.
    public var dash: [CGFloat]

    /// How rounded the box's corners are.
    public var cornerRadius: CGFloat

    /// The space between the box and what it holds.
    public var padding: EdgeInsets

    /// The colour of the title.
    public var titleColor: Color

    /// The point size of the title.
    public var titleSize: CGFloat

    /// The weight of the title.
    public var titleWeight: Font.Weight

    /// Where the title sits across the top of the box.
    public var titleAlignment: HorizontalAlignment

    /// The space between the title and what the box holds.
    public var titleSpacing: CGFloat

    /// Creates a cluster style.
    public init(
        fill: some ShapeStyle & Sendable = Color(white: 0.97),
        stroke: Color = Color(white: 0.6),
        strokeWidth: CGFloat = 1.5,
        dash: [CGFloat] = [],
        cornerRadius: CGFloat = 16,
        padding: EdgeInsets = EdgeInsets(top: 16, leading: 22, bottom: 22, trailing: 22),
        titleColor: Color = Color(white: 0.35),
        titleSize: CGFloat = 15,
        titleWeight: Font.Weight = .semibold,
        titleAlignment: HorizontalAlignment = .leading,
        titleSpacing: CGFloat = 16
    ) {
        self.fill = fill
        self.stroke = stroke
        self.strokeWidth = strokeWidth
        self.dash = dash
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.titleColor = titleColor
        self.titleSize = titleSize
        self.titleWeight = titleWeight
        self.titleAlignment = titleAlignment
        self.titleSpacing = titleSpacing
    }

    /// The style a cluster has when nothing says otherwise.
    public static let standard = ClusterStyle()

    /// This style with some of it changed — see ``NodeStyle/with(_:)``.
    public func with(_ change: (inout ClusterStyle) -> Void) -> ClusterStyle {
        var style = self
        change(&style)
        return style
    }
}

extension EnvironmentValues {
    @Entry var clusterStyle: ClusterStyle = .standard
}

public extension View {
    /// Sets the style of every cluster in this view — for a ``FigureView``,
    /// every cluster in the figure that does not have a style of its own.
    func clusterStyle(_ style: ClusterStyle) -> some View {
        environment(\.clusterStyle, style)
    }
}

public extension FigureElement {
    /// Sets the style of every cluster in this element that does not have a
    /// style of its own — this one, if it is a cluster.
    func clusterStyle(_ style: ClusterStyle) -> ClusterStyled<Self> {
        ClusterStyled(self) { $0 = style }
    }

    /// Changes the style around this element for every cluster in it that does
    /// not have a style of its own, and leaves the rest of it.
    ///
    /// ```swift
    /// Cluster(.vpc, title: "VPC") { … }
    ///     .clusterStyle { $0.stroke = .orange }
    /// ```
    func clusterStyle(_ restyle: @escaping @Sendable (inout ClusterStyle) -> Void) -> ClusterStyled<Self> {
        ClusterStyled(self, restyle: restyle)
    }
}

/// An element whose clusters have been given a style.
///
/// It adds nothing to the arrangement's shape, as ``NodeStyled`` adds nothing.
public struct ClusterStyled<Wrapped: FigureElement>: FigureElement {
    private let wrapped: Wrapped

    /// Makes the style around the element the element's own.
    private let change: @Sendable (inout ClusterStyle) -> Void

    init(_ wrapped: Wrapped, restyle: @escaping @Sendable (inout ClusterStyle) -> Void) {
        self.wrapped = wrapped
        self.change = restyle
    }

    /// The element, with the style in its environment.
    public var elementBody: some View {
        wrapped.elementBody
            .transformEnvironment(\.clusterStyle, transform: change)
    }

    /// The element's placements, unchanged.
    public var placements: [Placement] {
        wrapped.placements
    }
}
