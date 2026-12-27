import SwiftUI

/// A view that displays code with syntax highlighting.
///
/// This view takes in raw code as a string and applies syntax highlighting based on the specified `XcodeTheme`.
/// The code is drawn at `maxFontSize`, one line per line with no wrapping. When it does not fit the space it is given,
/// it shrinks as a whole until it does, so a long listing stays whole; it never grows past `maxFontSize`.
///
/// The view takes the size of the code as drawn, not the space it is offered: give it a frame to make it larger,
/// and a background behind that frame to fill it with the theme's colour.
public struct Code: View {
    private let theme: XcodeTheme
    private let lineGroup: LineGroup
    private let maxFontSize: CGFloat
    private let isScrollViewEnabled: Bool

    /// The size of the code at `maxFontSize`, measured once it has been laid out.
    @State private var naturalSize: CGSize?

    /// Initializes a `Code` view with the specified theme and code string.
    ///
    /// - Parameters:
    ///   - theme: The `XcodeTheme` to be used for syntax highlighting. Defaults to `BasicTheme` if not specified.
    ///   - maxFontSize: The size the code is drawn at when it fits; it shrinks below this when it does not.
    ///     Defaults to 36. The padding around the code follows it.
    ///   - isScrollViewEnabled: A Boolean indicating if the content is placed on a `ScrollView`. The view then fills
    ///     the space it is offered, and the code shrinks to its width only and scrolls vertically.
    ///   - code: The raw code string to be displayed and highlighted.
    public init(
        theme: XcodeTheme = BasicTheme(),
        maxFontSize: CGFloat = 36,
        isScrollViewEnabled: Bool = false,
        code: String
    ) {
        self.theme = theme
        self.lineGroup = CodeTokenizer(language: .swift).lineGroup(for: code)
        self.maxFontSize = maxFontSize
        self.isScrollViewEnabled = isScrollViewEnabled
    }

    /// The content of the view.
    @ViewBuilder
    public var body: some View {
        if isScrollViewEnabled {
            scrolling
        }
        else {
            shrinking
        }
    }
}

private extension Code {
    /// The code at `maxFontSize`, reporting its size. `scaleEffect` applied after this does not change it.
    var lines: some View {
        LineGroupView(theme: theme, lineGroup: lineGroup)
            .font(.system(size: maxFontSize, weight: .regular, design: .monospaced))
            .padding(maxFontSize * 2 / 3)
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: \.size) { size in
                naturalSize = size
            }
    }

    @ViewBuilder
    var shrinking: some View {
        if let naturalSize, naturalSize.width > 0, naturalSize.height > 0 {
            GeometryReader { proxy in
                lines
                    .scaleEffect(scale(fitting: proxy.size, natural: naturalSize))
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(
                idealWidth: naturalSize.width,
                maxWidth: naturalSize.width,
                idealHeight: naturalSize.height,
                maxHeight: naturalSize.height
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
            ScrollView(.vertical) {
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

    /// How much the code shrinks to fit `space`: 1 when it fits already.
    func scale(fitting space: CGSize, natural: CGSize) -> CGFloat {
        guard natural.width > 0, natural.height > 0 else {
            return 1
        }
        return min(space.width / natural.width, space.height / natural.height, 1)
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
            if elements.isEmpty {
                // An empty stack has no height, and the lines around a blank one would close up.
                Text(verbatim: " ")
            }
            ForEach(0..<elements.endIndex, id: \.self) { j in
                let element = elements[j]
                switch element {
                case .token(let text, let tokenType):
                    Text(verbatim: text)
                        .foregroundStyle(theme.color(for: tokenType))
                        .fontWeight(tokenType == .keyword ? theme.keywordWeight : nil)

                case .plainText(let text):
                    Text(verbatim: text)
                        .foregroundStyle(theme.plainText)

                case .whiteSpace(let text):
                    Text(verbatim: text)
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
