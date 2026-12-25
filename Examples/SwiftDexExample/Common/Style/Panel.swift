import SwiftUI

/// The deck's colours, from the light of the aurora behind it.
extension Color {
    static let auroraBlue = Color(red: 0.50, green: 0.70, blue: 1.00)
    static let auroraViolet = Color(red: 0.72, green: 0.60, blue: 1.00)
    static let auroraRose = Color(red: 1.00, green: 0.56, blue: 0.66)
    static let auroraAmber = Color(red: 1.00, green: 0.72, blue: 0.46)
}

extension View {
    /// Puts the view on a pane the aurora shows through.
    func panel(_ tint: Color = .white) -> some View {
        background(tint.opacity(0.1))
            .framed(tint.opacity(0.35))
    }

    /// Rounds the view's corners, and draws a thin edge around it that keeps
    /// it apart from the dark.
    func framed(_ edge: Color = .white.opacity(0.14)) -> some View {
        clipShape(.rect(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(edge, lineWidth: 2)
            }
    }
}
