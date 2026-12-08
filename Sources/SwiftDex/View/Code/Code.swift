import SwiftUI

/// A view that displays code with syntax highlighting.
///
/// This view takes in raw code as a string and applies syntax highlighting based on the specified `XcodeTheme`.
/// The code is laid out at its natural size, one line per line with no wrapping, and then scaled as a whole
/// according to `sizing`. By default it shrinks to fit the space it is given but never grows past its natural size,
/// so a long listing stays whole and a short one keeps the size of the text around it.
///
/// The view takes the size of the scaled code, not the space it is offered: give it a frame to make it larger,
/// and a background behind that frame to fill it with the theme's colour.
public struct Code: View {
    /// How `Code` scales its content to the space it is given.
    public enum Sizing: Sendable {
        /// Shrink the code until it fits, width and height, but never enlarge it. The default.
        case shrinkToFit
        /// Scale the code up or down until it fills the space in one direction and fits in the other.
        case fit
        /// Keep the code at its natural size, whatever the space.
        case natural
    }

    private let theme: XcodeTheme
    private let lineGroup: LineGroup
    private let sizing: Sizing
    private let isScrollViewEnabled: Bool

    /// The size of the code before scaling, measured once it has been laid out.
    @State private var naturalSize: CGSize?

    /// Initializes a `Code` view with the specified theme and code string.
    ///
    /// - Parameters:
    ///   - theme: The `XcodeTheme` to be used for syntax highlighting. Defaults to `BasicTheme` if not specified.
    ///   - sizing: How the code is scaled to the space it is given. Defaults to `.shrinkToFit`.
    ///   - isScrollViewEnabled: A Boolean indicating if the content is placed on a `ScrollView`. The view then fills
    ///     the space it is offered; the code is scaled to the width only (per `sizing`) and scrolls vertically, or
    ///     scrolls both ways with `.natural`.
    ///   - code: The raw code string to be displayed and highlighted.
    public init(
        theme: XcodeTheme = BasicTheme(),
        sizing: Sizing = .shrinkToFit,
        isScrollViewEnabled: Bool = false,
        code: String
    ) {
        self.theme = theme
        self.lineGroup = CodeTokenizer(language: .swift).lineGroup(for: code)
        self.sizing = sizing
        self.isScrollViewEnabled = isScrollViewEnabled
    }

    /// The content of the view.
    @ViewBuilder
    public var body: some View {
        if isScrollViewEnabled {
            scrolling
        }
        else {
            scaled
        }
    }
}

private extension Code {
    /// The code at its natural size, reporting that size. `scaleEffect` applied after this does not change it.
    var lines: some View {
        LineGroupView(theme: theme, lineGroup: lineGroup)
            .font(.system(size: 36, weight: .regular, design: .monospaced))
            .padding(24)
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: \.size) { size in
                naturalSize = size
            }
    }

    @ViewBuilder
    var scaled: some View {
        if let naturalSize, naturalSize.width > 0, naturalSize.height > 0 {
            GeometryReader { proxy in
                lines
                    .scaleEffect(scale(fitting: proxy.size, natural: naturalSize))
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(
                idealWidth: naturalSize.width,
                maxWidth: sizing == .fit ? nil : naturalSize.width,
                idealHeight: naturalSize.height,
                maxHeight: sizing == .fit ? nil : naturalSize.height
            )
            .aspectRatio(naturalSize, contentMode: .fit)
            .background(theme.background)
            .clipped()
        }
        else {
            // The first layout, before the code has been measured.
            lines
                .background(theme.background)
        }
    }

    var scrolling: some View {
        GeometryReader { proxy in
            let natural = naturalSize ?? proxy.size
            let ratio = scale(fitting: CGSize(width: proxy.size.width, height: .infinity), natural: natural)
            ScrollView(sizing == .natural ? [.vertical, .horizontal] : .vertical) {
                lines
                    .scaleEffect(ratio, anchor: .topLeading)
                    .frame(
                        width: natural.width * ratio,
                        height: natural.height * ratio,
                        alignment: .topLeading
                    )
            }
        }
        .background(theme.background)
    }

    func scale(fitting space: CGSize, natural: CGSize) -> CGFloat {
        guard natural.width > 0, natural.height > 0 else {
            return 1
        }
        let fitting = min(space.width / natural.width, space.height / natural.height)
        switch sizing {
        case .shrinkToFit:
            return min(fitting, 1)

        case .fit:
            return fitting

        case .natural:
            return 1
        }
    }
}

private struct LineGroupView: View {
    let theme: XcodeTheme
    let lineGroup: LineGroup

    @ViewBuilder
    var body: some View {
        let elements = lineGroup.elements
        VStack(alignment: .leading) {
            ForEach(0..<elements.endIndex, id: \.self) { i in
                let element = elements[i]
                switch element {
                case .singleLine(let elements):
                    LineView(theme: theme, elements: elements)

                case .lineGroup(let group):
                    LineGroupView(theme: theme, lineGroup: group)
                }
            }
        }
        .fixedSize()
    }
}

private struct LineView: View {
    let theme: XcodeTheme
    let elements: [HorizontalElement]

    @ViewBuilder
    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            ForEach(0..<elements.endIndex, id: \.self) { j in
                let element = elements[j]
                switch element {
                case .token(let text, let tokenType):
                    Text(.init(text))
                        .foregroundStyle(theme.color(for: tokenType))
                        .fontWeight(tokenType == .keyword ? theme.keywordWeight : nil)

                case .plainText(let text):
                    Text(.init(text))
                        .foregroundStyle(theme.plainText)

                case .whiteSpace(let text):
                    Text(.init(text))
                }
            }
        }
    }
}

private extension XcodeTheme {
    func color(for token: TokenType) -> SwiftUI.Color {
        switch token {
        case .keyword:
            keyword

        case .string:
            string

        case .type:
            type

        case .call:
            call

        case .number:
            number

        case .comment:
            comment

        case .property:
            property

        case .dotAccess:
            dotAccess

        case .preprocessing:
            preprocessing
        }
    }
}
