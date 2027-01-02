import SwiftDex
import SwiftUI

package struct MyDeck: Deck {
    package let title = "Introducing SwiftDex"
    package static let deckStyle: DeckStyle.Type = MyDeckStyle.self

    package init() {}

    package func background(at position: DeckPosition) -> some View {
        AuroraBackground(progress: position.progress)
    }

    package var flow: some Flow {
        Title(title: "Introducing SwiftDex")
            .next(Introduction(), transition: .customPush())
            .next(customViewsFlow, transition: .customPush())
            .next(customeAnimationFlow, transition: .customPush())
            .next(layoutFlow, transition: .customPush())
            .next(AboutFigure(), transition: .customPush())
            .next(FigureStyles(), transition: .customPush())
            .next(AboutSequence(), transition: .customPush())
            .next(Title(title: "Thank you"), transition: .customPush())
    }
}

private extension MyDeck {
    var customeAnimationFlow: some Flow {
        Title(title: "Custom Animations", chapter: 2)
            .next(AboutAction(), transition: .customPush())
            .next(AboutApply(), transition: .customPush())
            .next(AboutCamera(), transition: .customPush())
            .next(AboutCanvas(), transition: .customPush())
            .next(AboutTransition(), transition: .customPush())
            .next(AboutHighlight(), transition: .customPush())
    }

    var customViewsFlow: some Flow {
        Title(title: "Custom Views", chapter: 1)
            .next(AboutBullets(), transition: .customPush())
            .next(MultipleApplyByItem(), transition: .customPush())
            .next(AboutCode(), transition: .customPush())
            .next(AboutFlipper(), transition: .customPush())
            .next(AboutGif(), transition: .customPush())
            .next(AboutVideo(), transition: .customPush())
    }

    var layoutFlow: some Flow {
        Title(title: "Layout Flexibility", chapter: 3)
            .next(AboutStandardLayout(), transition: .customPush())
            .next(Layout1(), transition: .customPush())
            .next(Layout2(), transition: .customPush())
    }
}

#Preview {
    DeckPreview(deck: MyDeck())
}
