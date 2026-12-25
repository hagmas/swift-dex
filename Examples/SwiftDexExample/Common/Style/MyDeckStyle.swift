import SwiftDex
import SwiftUI

/// Light words on the dark, for the aurora behind them.
struct MyDeckStyle: DeckStyle {
    static let fontStyle: FontStyle.Type = MyFontStyle.self
    static let colorStyle: ColorStyle.Type = MyColorStyle.self
}

private struct MyFontStyle: FontStyle {
    static func overrideSize(textStyle: TextStyle) -> CGFloat? {
        switch textStyle {
        case .title: 88
        case .subtitle: 52
        default: nil
        }
    }

    static func overrideWeight(textStyle: TextStyle) -> Font.Weight? {
        textStyle == .title ? .semibold : nil
    }
}

private struct MyColorStyle: ColorStyle {
    static let backgroundColor = Color(red: 0.018, green: 0.019, blue: 0.03)

    static func overrideTextColor(textStyle: TextStyle) -> Color? {
        textStyle == .body ? .white.opacity(0.82) : .white
    }
}
