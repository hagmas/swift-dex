import SwiftUI

/// Rows of dots, to fill any shape with.
///
/// ```swift
/// ClusterStyle(fill: Dots(color: .purple.opacity(0.3)))
/// ```
struct Dots: ShapeStyle {
    var color: Color

    /// The colour between the dots.
    var ground = Color.clear

    /// How wide a dot is.
    var size: CGFloat = 2.5

    /// How far the middle of one dot is from the next's.
    var spacing: CGFloat = 8

    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        let dots = self
        let tile = CGSize(width: spacing, height: spacing)
        return ImagePaint(
            image: Image(size: tile) { context in
                let inset = (dots.spacing - dots.size) / 2
                context.fill(Path(CGRect(origin: .zero, size: tile)), with: .color(dots.ground))
                context.fill(
                    Path(ellipseIn: CGRect(x: inset, y: inset, width: dots.size, height: dots.size)),
                    with: .color(dots.color)
                )
            }
        )
    }
}
